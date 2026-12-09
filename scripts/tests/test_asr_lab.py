import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from asr_lab import percentile, summarize, word_error_rate


class AsrLabTest(unittest.TestCase):
    def test_percentiles(self):
        self.assertEqual(percentile([10, 20, 30], .5), 20)
        self.assertIsNone(percentile([], .95))

    def test_wer_requires_reference_and_counts_omissions(self):
        self.assertEqual(word_error_rate('Hoje eu vou ler.', 'Hoje vou ler')['wer'], .25)
        self.assertEqual(word_error_rate('Ação!', 'acao')['wer'], 0)
        with self.assertRaises(ValueError):
            word_error_rate('', 'texto')

    def test_trace_reports_gaps_without_calling_coverage_accuracy(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / 'trace.json'
            p.write_text(json.dumps({'build': 'test', 'audio': {'sample_count': 4},
                'events': [
                    {'event': 'audio_pcm_chunk', 'sample_start': 0, 'sample_count': 2},
                    {'event': 'audio_pcm_chunk', 'sample_start': 2, 'sample_count': 2},
                    {'event': 'alignment', 'final': True, 'cursor_gap': 1},
                    {'event': 'timed_script_matches', 'indices': [1, 2, 2]},
                    {'event': 'asr_ack', 'decode_ms': 200, 'pending_ms': 50},
                ]}))
            metrics = summarize(p)
            self.assertTrue(metrics['pcm_contiguous'])
            self.assertEqual(metrics['distinct_matched_indices'], 2)
            self.assertEqual(metrics['final_cursor_gaps'], 1)
            self.assertEqual(metrics['decode_median_ms'], 200)
