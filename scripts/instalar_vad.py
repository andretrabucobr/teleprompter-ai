#!/usr/bin/env python3
"""Fetch optional official Silero model for Build 43's shadow detector."""
import hashlib
import urllib.request
from pathlib import Path

URL = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx'
DEST = Path(__file__).resolve().parents[1] / 'assets/models/streaming/silero_vad.onnx'


def main():
    DEST.parent.mkdir(parents=True, exist_ok=True)
    temp = DEST.with_suffix('.tmp')
    try:
        with urllib.request.urlopen(URL, timeout=60) as response:
            data = response.read(10_000_001)
        if not 100_000 <= len(data) <= 10_000_000:
            raise ValueError('Unexpected Silero model size')
        temp.write_bytes(data)
        temp.replace(DEST)
        print('Silero asset:', len(data), 'bytes; SHA256:', hashlib.sha256(data).hexdigest())
    except Exception as exc:
        temp.unlink(missing_ok=True)
        DEST.unlink(missing_ok=True)
        print('Optional Silero unavailable; stable energy VAD retained:', exc)


if __name__ == '__main__':
    main()
