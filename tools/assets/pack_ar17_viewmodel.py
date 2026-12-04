"""Rebuild the approved AR-17 rig. Pass its artist GLB to refresh the source rig and 4K texture maps."""

import gzip
import io
import json
import shutil
import struct
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
SOURCE = HERE / "sources" / "ar17_rig.glb.gz"
OUTPUT = HERE.parents[1] / "assets/models/viewmodels/ar17.glb"


def unpack(raw: bytes) -> tuple[dict, bytes]:
    size = struct.unpack_from("<I", raw, 12)[0]
    return json.loads(raw[20 : 20 + size]), raw[28 + size :]


def glb(doc: dict, buffer: bytes) -> bytes:
    buffer += bytes(-len(buffer) % 4)
    doc["buffers"][0]["byteLength"] = len(buffer)
    header = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack("<4sIIII", b"glTF", 2, 28 + len(header) + len(buffer), len(header), 0x4E4F534A)
        + header
        + struct.pack("<I4s", len(buffer), b"BIN\0")
        + buffer
    )


def write_map(target: Path, data: bytes) -> None:
    if target.stem.endswith("_base_color"):
        target.write_bytes(data)
        return
    # Round data channels to the nearest four byte levels before VRAM compression.
    # This preserves all 4096 texels per axis within ADR 0014's combined PNG size cap.
    levels = [min(255, ((i + 2) // 4) * 4) for i in range(256)]
    with Image.open(io.BytesIO(data)) as original:
        original.convert("RGB").point(levels * 3).save(target, compress_level=6)


def refresh(source: Path) -> None:
    doc, payload = unpack(source.read_bytes())
    views = doc["bufferViews"]
    images = {image.pop("bufferView"): image for image in doc["images"]}
    remap = {}
    kept = []
    buffer = bytearray()
    for i, view in enumerate(views):
        start = view.get("byteOffset", 0)
        data = payload[start : start + view["byteLength"]]
        if i in images:
            image = images[i]
            image["uri"] = image["name"] + ".png"
            write_map(OUTPUT.parent / image["uri"], data)
        else:
            remap[i] = len(kept)
            buffer.extend(bytes(-len(buffer) % 4))
            view["byteOffset"] = len(buffer)
            buffer.extend(data)
            kept.append(view)
    for accessor in doc["accessors"]:
        accessor["bufferView"] = remap[accessor["bufferView"]]
    doc["bufferViews"] = kept
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    SOURCE.write_bytes(gzip.compress(glb(doc, buffer), mtime=0))


def build(output: Path = OUTPUT) -> None:
    doc, buffer = unpack(gzip.decompress(SOURCE.read_bytes()))
    # Keep the authored framing marker and sight anchor. The game supplies its own camera and reticle.
    doc.pop("cameras")
    for node in doc["nodes"]:
        node.pop("camera", None)
        if node["name"] in ("ar17_hs510c_dot_low", "ar17_case_prop_low"):
            # The loose prop is concealed in every approved clip. Keep its bone and attachment node.
            node.pop("mesh")
    # DCC importers preview the first clip. Idle exposes all geometry at its authored scale.
    doc["animations"].sort(key=lambda action: action["name"] != "ar17_idle")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(glb(doc, buffer))
    if output.parent.resolve() != OUTPUT.parent:
        for image in doc["images"]:
            shutil.copyfile(OUTPUT.parent / image["uri"], output.parent / image["uri"])


if __name__ == "__main__":
    if len(sys.argv) > 1:
        refresh(Path(sys.argv[1]))
    build()
