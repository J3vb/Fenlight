"""check_outputs.py: the build and the committed models match the MODELS list.

Run from the repo root: python -m pytest tools/assets/tests
"""

import io
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import check_outputs
from PIL import Image

EXPECTED = ["kit/wall_panel.glb", "props/crate_stack.glb"]


def write(root, rel_path: str, data: bytes = b"glTF") -> None:
    path = root / rel_path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def run(tmp_path) -> int:
    built, committed = tmp_path / "built", tmp_path / "committed"
    built.mkdir(exist_ok=True)
    committed.mkdir(exist_ok=True)
    return check_outputs.main(["--built", str(built), "--committed", str(committed)], EXPECTED)


def test_full_build_and_matching_commit_pass(tmp_path):
    for rel_path in EXPECTED:
        write(tmp_path / "built", rel_path)
        write(tmp_path / "committed", rel_path)
    assert run(tmp_path) == 0


def test_missing_build_output_fails(tmp_path):
    write(tmp_path / "built", "kit/wall_panel.glb")
    assert check_outputs.missing_outputs(EXPECTED, str(tmp_path / "built")) == ["props/crate_stack.glb"]
    assert run(tmp_path) == 1


def test_empty_build_output_fails(tmp_path):
    write(tmp_path / "built", "kit/wall_panel.glb")
    write(tmp_path / "built", "props/crate_stack.glb", b"")
    assert check_outputs.missing_outputs(EXPECTED, str(tmp_path / "built")) == ["props/crate_stack.glb"]


def test_stray_committed_glb_fails(tmp_path):
    for rel_path in EXPECTED:
        write(tmp_path / "built", rel_path)
    write(tmp_path / "committed", "props/old_crate.glb")
    write(tmp_path / "committed", "props/old_crate.glb.import", b"")
    assert check_outputs.stray_models(EXPECTED, str(tmp_path / "committed")) == [os.path.join("props", "old_crate.glb")]
    assert run(tmp_path) == 1


def test_real_model_list_matches_committed_models():
    import build_models

    expected = [rel_path for rel_path, _build in build_models.MODELS.values()]
    expected += check_outputs.tripo_models(check_outputs.TRIPO)
    assert check_outputs.stray_models(expected, os.path.join(check_outputs.REPO, "assets", "models")) == []


def test_tripo_manifest_rows_are_not_strays(tmp_path):
    manifests = tmp_path / "tripo"
    manifests.mkdir()
    (manifests / "town.json").write_text('[{"name": "stall_trader", "folder": "town_large"}]', encoding="utf-8")
    write(tmp_path / "committed", "town_large/stall_trader.glb")
    found = check_outputs.tripo_models(str(manifests))
    assert found == ["town_large/stall_trader.glb"]
    assert check_outputs.stray_models(EXPECTED + found, str(tmp_path / "committed")) == []


def test_every_made_tripo_model_has_a_file():
    """Rows tripo_make.py has run are marked made; rows still waiting for an image or a run are not."""
    made = check_outputs.tripo_models(check_outputs.TRIPO, made_only=True)
    assert made, "the Lantern Post stalls are made"
    for rel_path in made:
        assert os.path.isfile(os.path.join(check_outputs.REPO, "assets", "models", rel_path)), rel_path


def test_authored_viewmodel_rebuilds_with_its_textures(tmp_path):
    import pack_ar17_viewmodel as viewmodel

    target = tmp_path / "viewmodels" / "ar17.glb"
    viewmodel.build(target)
    assert target.read_bytes() == viewmodel.OUTPUT.read_bytes()
    model, _ = viewmodel.unpack(target.read_bytes())
    assert len(model["images"]) == 3
    assert sum((target.parent / image["uri"]).stat().st_size for image in model["images"]) <= 16 * 1024 * 1024
    for image in model["images"]:
        with Image.open(target.parent / image["uri"]) as texture:
            assert texture.size == (4096, 4096)
        assert (target.parent / image["uri"]).read_bytes() == (viewmodel.OUTPUT.parent / image["uri"]).read_bytes()


def test_data_maps_round_each_channel_by_at_most_two_levels(tmp_path):
    import pack_ar17_viewmodel as viewmodel

    original = Image.frombytes("RGB", (256, 1), bytes(range(256)) * 3)
    buffer = io.BytesIO()
    original.save(buffer, format="PNG")
    for role in ["normal_gl", "orm"]:
        path = tmp_path / f"ar17_{role}.png"
        viewmodel.write_map(path, buffer.getvalue())
        with Image.open(path) as result:
            differences = [abs(a - b) for a, b in zip(original.tobytes(), result.tobytes(), strict=True)]
            assert max(differences) <= 2
    path = tmp_path / "ar17_base_color.png"
    viewmodel.write_map(path, buffer.getvalue())
    assert path.read_bytes() == buffer.getvalue()
