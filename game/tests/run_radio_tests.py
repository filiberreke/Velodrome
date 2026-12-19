#!/usr/bin/env python3
"""Exercise the radio against local HTTP, using a generated MP3. Needs Godot and ffmpeg."""
import functools
import http.server
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)
    audio = path / "test.mp3"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i",
                    "sine=frequency=440:duration=12", "-codec:a", "libmp3lame",
                    "-b:a", "64k", str(audio)], check=True)
    (path / "feed.xml").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:dc="http://purl.org/dc/elements/1.1/" version="2.0"><channel><title>Test Show</title>
<item><title><![CDATA[Road &amp; Track]]></title><guid>https://example.test/episode/1</guid><source url="https://example.test/feed">Test Show</source><itunes:duration>00:00:12</itunes:duration><dc:language>nl</dc:language><enclosure url="http://127.0.0.1:18765/test.mp3" type="audio/mpeg" length="{audio.stat().st_size}"/></item>
<item><title>Duplicate</title><guid>https://example.test/episode/1</guid><enclosure url="http://127.0.0.1:18765/test.mp3" type="audio/mpeg"/></item>
<item><title>Not MP3</title><enclosure url="https://example.test/video" type="video/mp4"/></item>
<item><title>Second episode</title><guid>https://example.test/episode/2</guid><source>Test Show</source><itunes:duration>12</itunes:duration><dc:language>en</dc:language><enclosure url="http://127.0.0.1:18765/test.mp3" type="audio/mpeg" length="{audio.stat().st_size}"/></item>
</channel></rss>''', encoding="utf-8")
    if len(sys.argv) > 1:
        (path / "wielerpraat.xml").write_bytes(Path(sys.argv[1]).read_bytes())
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=tmp)
    if len(sys.argv) > 2:
        (path / "wielerpraat-episode.mp3").write_bytes(Path(sys.argv[2]).read_bytes())
    with http.server.ThreadingHTTPServer(("127.0.0.1", 18765), handler) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        env = os.environ.copy()
        for key in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]:
            env[key] = str(path / key)
        try:
            subprocess.run([GODOT, "--headless", "--path", str(ROOT), "--script",
                            "res://tests/test_radio.gd", "--", tmp], env=env, check=True, timeout=60)
        finally:
            server.shutdown()
