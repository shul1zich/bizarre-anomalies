"""Offline-only checks for the exact game/preview assets and the supplied skin."""
import base64
import io
import json
import re
import wave
from pathlib import Path

addon = Path(__file__).resolve().parents[1]
src = addon / "lua/bizarre/revenant"
html = (addon.parent / "preview/Final_Requiem.html").read_text(encoding="utf-8")
script = (src / "cl_descent.lua").read_text(encoding="utf-8")
assert html.count(script.replace("\\", "\\\\").replace("`", "\\`")) == 1
assert not re.search(r'(?:src|href)=[\'"]https?://|url\(https?://', html)
assets = json.loads(re.search(r",raw=(\{[^}]+\})", html)[1])
assert base64.b64decode(assets.pop('horizon'), validate=True).startswith(b'\xff\xd8')
paths = {p.stem: p for p in (addon / "materials/bizarre_anomalies/requiem").glob("*.png")}
assert len(assets) == 17 and assets.keys() == paths.keys()
for name, path in paths.items():
    data = base64.b64decode(assets[name], validate=True)
    assert data == path.read_bytes() and data.startswith(b"\x89PNG"), name
sound = re.search("audio/wav;base64,([A-Za-z0-9+/=]+)", html)[1]
pcm = base64.b64decode(sound, validate=True)
assert pcm == (addon / "sound/schultz/requiem/descent.wav").read_bytes()
with wave.open(io.BytesIO(pcm)) as f:
    assert f.getparams()[:4] == (1, 2, 44100, 6.5*44100)
    assert len(f.readframes(f.getnframes())) == 6.5*44100*2
print("PASS standalone player embeds game Lua, 17 textures and 6.5 seconds of PCM")

preset = json.loads((addon / "tests/fixtures/form2.json").read_text(encoding="utf-8"))
life = (src / "sv_life.lua").read_text(encoding="utf-8")
form = life.split("local form={")[1].split("\n}")[0]
assert re.search(r"model='([^']+)'", form)[1] == preset["model"]
assert int(re.search(r"skin=(\d+)", form)[1]) == preset["skin"]
assert {int(i): int(v) for i, v in re.findall(r"\[(\d+)\]=(\d+)", form)} == {
    group["id"]: group["value"] for group in preset["bodygroups"].values()
}
assert [float(v) for v in re.search(r"tint=Vector\(([^)]+)\)", form)[1].split(",")] == [
    preset["playerColor"][axis] for axis in "xyz"
]
assert preset["submaterials"] == [] and "p:SetSubMaterial()" in life
print("PASS form2 model, skin, bodygroups, playerColor and submaterials")
