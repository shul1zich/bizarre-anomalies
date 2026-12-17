"""Check that the stand-alone player embeds the shipped artwork and Lua unchanged."""
import base64
import io
import json
import re
import struct
import wave
import zlib
from pathlib import Path

addon = Path(__file__).resolve().parents[1]
html = (addon.parent / "preview/Memento_Mori.html").read_text(encoding="utf-8")
lua = addon / "lua/bizarre/revenant"

for script in ["cl_mori.lua", "cl_lettering.lua"]:
    source = (lua / script).read_text(encoding="utf-8")
    assert html.count(source.replace("\\", "\\\\").replace("`", "\\`")) == 1, script

assert not re.search(r'(?:src|href)=[\'"]https?://|url\(https?://', html)
for key, folder, ext in (("data", "materials/bizarre_anomalies/mori", "png"),
                         ("wav", "sound/schultz/mori", "wav")):
    embedded = json.loads(re.search(r"," + key + r"=(\{[^}]+\})", html)[1])
    paths = {p.stem: p for p in (addon / folder).glob("*." + ext)}
    assert paths and paths.keys() == embedded.keys(), folder
    for name, file in paths.items():
        raw = file.read_bytes()
        assert raw == base64.b64decode(embedded[name], validate=True), name
        if ext == "wav":
            with wave.open(io.BytesIO(raw)) as sample:
                assert sample.getparams()[:3] == (1, 2, 44100), name
                assert sample.getnframes() > 0 and any(sample.readframes(sample.getnframes()))
        else:
            assert raw[:8] == b"\x89PNG\r\n\x1a\n" and raw[25] == 6, name
            width, height = struct.unpack(">II", raw[16:24])
            assert (width, height) == (2048, 1024) if name == "lettering" else width == height
            pos = 8
            while pos < len(raw):
                n = int.from_bytes(raw[pos:pos+4], "big")
                end = pos + 8 + n
                assert zlib.crc32(raw[pos+4:end]) == int.from_bytes(raw[end:end+4], "big"), name
                pos = end + 4
            assert pos == len(raw) and raw[-8:-4] == b"IEND"
    print(f"{len(paths)} {ext} files match the embedded preview")
print("HUD renderer and lettering match")
