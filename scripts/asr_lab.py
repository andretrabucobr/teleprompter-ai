#!/usr/bin/env python3
"""Private local lab: summarize trace logs or re-decode a recorded WAV."""
import argparse
import json
import re
import unicodedata
import time
import wave
from pathlib import Path


def percentile(values, p):
    values = sorted(values)
    if not values:
        return None
    i = (len(values) - 1) * p
    a = int(i)
    b = min(a + 1, len(values) - 1)
    return round(values[a] + (values[b] - values[a]) * (i - a), 3)


def normalize_words(text):
    value = unicodedata.normalize('NFKD', text.casefold())
    value = ''.join(c for c in value if not unicodedata.combining(c))
    return re.findall(r'[a-z0-9]+', value)


def word_error_rate(reference, hypothesis):
    ref, hyp = normalize_words(reference), normalize_words(hypothesis)
    if not ref:
        raise ValueError('Reference must contain spoken words')
    # Levenshtein distance, linear memory; punctuation and accents ignored.
    row = list(range(len(hyp) + 1))
    for i, token in enumerate(ref, 1):
        current = [i]
        for j, other in enumerate(hyp, 1):
            current.append(min(row[j] + 1, current[-1] + 1,
                               row[j - 1] + (token != other)))
        row = current
    return {'reference_words': len(ref), 'edit_distance': row[-1],
            'wer': row[-1] / len(ref)}


def summarize(path):
    data = json.loads(path.read_text(encoding='utf-8'))
    events = data['events']
    def kind(name):
        return [e for e in events if e.get('event') == name]
    acks = kind('asr_ack')
    decodes = [e['decode_ms'] for e in acks if e.get('decode_ms') is not None]
    align = kind('alignment')
    finals = [e for e in align if e.get('final')]
    indices = {i for e in kind('timed_script_matches') for i in e.get('indices', [])}
    paints = [e['duration_us'] / 1000 for e in kind('reader_paint')
              if e.get('index', -1) >= 0 and 'duration_us' in e]
    pcm = kind('audio_pcm_chunk')
    audio = data.get('audio') or {}
    expected = 0
    contiguous = True
    for event in pcm:
        if event['sample_start'] != expected:
            contiguous = False
        expected = event['sample_start'] + event['sample_count']
    neural = kind('vad_neural_shadow')
    # Shadow states must be compared on AUDIO time, not callback wall time.
    # Epochs can restart at seek; do not aggregate ambiguous cross-epoch time.
    return {
        'file': path.name, 'build': data.get('build'), 'events': len(events),
        'audio_seconds': audio.get('duration_ms', 0) / 1000,
        'pcm_contiguous': contiguous and expected == audio.get('sample_count', 0),
        'dropped_trace_events': data.get('dropped_events'),
        'decode_median_ms': percentile(decodes, .5), 'decode_p95_ms': percentile(decodes, .95),
        'pending_peak_ms': max((e.get('pending_ms', 0) for e in acks), default=0),
        'asr_drop_events': len(kind('asr_drop')),
        'last_ack_rtf': acks[-1].get('rtf') if acks else None,
        'paint_median_ms': percentile(paints, .5),
        'paint_p95_ms': percentile(paints, .95),
        'highlight_requests': len(kind('highlight_requested')),
        'distinct_matched_indices': len(indices),
        'finals': len(finals), 'final_cursor_gaps': sum(bool(e.get('cursor_gap')) for e in finals),
        'seeks': len(kind('seek')), 'capture_sessions': len(kind('mic_capture_start')),
        'permission_ms': [e.get('elapsed_ms') for e in kind('mic_permission_check_end')],
        'model_wait_ms': [e.get('elapsed_ms') for e in kind('asr_cache_take_end')],
        'shadow_samples': len(neural),
        'shadow_inference_us_total': sum(e.get('inference_us', 0) for e in neural),
        'shadow_status': [e.get('state') for e in kind('vad_neural_status')],
        'hybrid_source_changes': len(kind('vad_hybrid_source')),
        'neural_overload_fallbacks': len(kind('vad_neural_overload_fallback')),
        'neural_delivery_p95_ms': percentile([e['delivery_lag_ms'] for e in neural if 'delivery_lag_ms' in e], .95),
        'coverage_warning': 'Matched indices are not WER; compare the same spoken range and seek pattern.',
    }


def redecode(args):
    import numpy as np
    import sherpa_onnx
    with wave.open(str(args.wav), 'rb') as source:
        if (source.getnchannels(), source.getsampwidth(), source.getframerate()) != (1, 2, 16000):
            raise ValueError('Expected PCM16 mono 16000 Hz')
        pcm = np.frombuffer(source.readframes(source.getnframes()), dtype='<i2').astype(np.float32) / 32768
    model = args.model
    for name in ('encoder.int8.onnx', 'decoder.int8.onnx', 'joiner.int8.onnx', 'tokens.txt'):
        if not (model / name).is_file():
            raise FileNotFoundError(model / name)
    reference = args.reference.read_text(encoding='utf-8') if args.reference else None
    results = []
    for penalty in args.blank:
        # Recreate recognizer for each independent setting.
        recognizer = sherpa_onnx.OnlineRecognizer.from_transducer(
            tokens=str(model / 'tokens.txt'), encoder=str(model / 'encoder.int8.onnx'),
            decoder=str(model / 'decoder.int8.onnx'), joiner=str(model / 'joiner.int8.onnx'),
            num_threads=args.threads, provider='cpu', sample_rate=16000,
            feature_dim=80, decoding_method='greedy_search', blank_penalty=penalty,
            enable_endpoint_detection=True, rule1_min_trailing_silence=8.0,
            rule2_min_trailing_silence=0.9, rule3_min_utterance_length=20.0)
        stream = recognizer.create_stream()
        if hasattr(stream, 'set_option'):
            stream.set_option('language', 'pt-BR')
        # Warm separate stream; no acoustic evidence enters test stream.
        warm = recognizer.create_stream()
        warm.accept_waveform(16000, np.zeros(32000, dtype=np.float32))
        while recognizer.is_ready(warm):
            recognizer.decode_stream(warm)
        del warm
        decoded = []
        partials = []
        segments = []
        last = ''
        start = time.perf_counter()
        # Same 50-ms PCM frames as the mobile worker, no real-time sleep.
        for offset in range(0, len(pcm), 800):
            stream.accept_waveform(16000, pcm[offset:offset + 800])
            while recognizer.is_ready(stream):
                before = time.perf_counter()
                recognizer.decode_stream(stream)
                decoded.append((time.perf_counter() - before) * 1000)
                text = recognizer.get_result(stream).strip()
                if text and text != last:
                    partials.append({'audio_end_ms': min(offset + 800, len(pcm)) / 16, 'text': text})
                    last = text
            if recognizer.is_endpoint(stream):
                if last:
                    segments.append(last)
                recognizer.reset(stream)
                last = ''
        stream.accept_waveform(16000, np.zeros(16000, dtype=np.float32))
        stream.input_finished()
        while recognizer.is_ready(stream):
            recognizer.decode_stream(stream)
        tail = recognizer.get_result(stream).strip()
        if tail:
            segments.append(tail)
        elapsed = time.perf_counter() - start
        duration = len(pcm) / 16000
        results.append({
            'blank_penalty': penalty, 'threads': args.threads,
            'duration_s': duration, 'processing_s': elapsed,
            'rtf': elapsed / duration if duration else None,
            'decode_median_ms': percentile(decoded, .5),
            'decode_p95_ms': percentile(decoded, .95),
            'segments': segments, 'partials': partials,
            'accuracy': word_error_rate(reference, ' '.join(segments)) if reference is not None else None,
            'warning': 'Desktop replay; endpoint guard and mobile UI not simulated; no WER without human reference.'
        })
        del stream, recognizer
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    trace = sub.add_parser('trace')
    trace.add_argument('logs', nargs='+', type=Path)
    replay = sub.add_parser('redecode')
    replay.add_argument('wav', type=Path)
    replay.add_argument('--model', type=Path, required=True)
    replay.add_argument('--threads', type=int, default=4)
    replay.add_argument('--blank', nargs='+', type=float, default=[0.0, 0.5, 0.75])
    replay.add_argument('--reference', type=Path, help='Human transcription of the actual WAV (not merely the expected script)')
    for cmd in (trace, replay):
        cmd.add_argument('--output', type=Path)
    args = parser.parse_args()
    result = [summarize(p) for p in args.logs] if args.command == 'trace' else redecode(args)
    body = json.dumps(result, ensure_ascii=False, indent=2)
    if args.output:
        args.output.write_text(body + '\n', encoding='utf-8')
    else:
        print(body)


if __name__ == '__main__':
    main()
