// Run from the repo root: node --test tools/assets/tests/validate_gltf.test.mjs
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";

const SCRIPT = "tools/assets/validate_gltf.mjs";
const GOOD = "assets/models/kit/wall_panel.glb";

function run(dir) {
  return spawnSync(process.execPath, [SCRIPT, dir], { encoding: "utf8" });
}

function folderWith(name, bytes) {
  const dir = mkdtempSync(join(tmpdir(), "gltf-"));
  mkdirSync(join(dir, "kit"));
  writeFileSync(join(dir, "kit", name), bytes);
  return dir;
}

test("committed models pass", () => {
  const result = run("assets/models");
  assert.equal(result.status, 0, result.stdout);
});

test("a valid model passes", () => {
  const dir = folderWith("ok.glb", readFileSync(GOOD));
  assert.equal(run(dir).status, 0);
});

test("a truncated model fails", () => {
  const bytes = readFileSync(GOOD);
  const dir = folderWith("cut.glb", bytes.subarray(0, bytes.length / 2));
  const result = run(dir);
  assert.equal(result.status, 1);
  assert.match(result.stdout, /FAIL kit\/cut\.glb/);
});

test("a model with a broken JSON chunk fails", () => {
  const bytes = Buffer.from(readFileSync(GOOD));
  const at = bytes.indexOf('"accessors"');
  bytes.write('"accessorz"', at);
  const dir = folderWith("bad.glb", bytes);
  const result = run(dir);
  assert.equal(result.status, 1);
  assert.match(result.stdout, /error/);
});

test("an empty folder fails", () => {
  const dir = mkdtempSync(join(tmpdir(), "gltf-"));
  assert.equal(run(dir).status, 1);
});

test("a good copy next to a bad one still fails the run", () => {
  const dir = folderWith("cut.glb", Buffer.from("glTF"));
  copyFileSync(GOOD, join(dir, "kit", "ok.glb"));
  const result = run(dir);
  assert.equal(result.status, 1);
  assert.match(result.stdout, /1\/2 models pass/);
});

test("an external texture must exist inside the validated folder", (context) => {
  const model = "assets/models/viewmodels/ar17.glb";
  const bytes = readFileSync(model);
  const dir = folderWith("ar17.glb", bytes);
  context.after(() => rmSync(dir, { recursive: true, force: true }));
  const json = JSON.parse(bytes.toString("utf8", 20, 20 + bytes.readUInt32LE(12)));
  const textures = json.images.map((image) => image.uri);
  assert.ok(textures.length > 0);
  assert.equal(run(dir).status, 1, "missing texture files fail validation");
  for (const texture of textures.slice(1)) {
    copyFileSync(join("assets/models/viewmodels", texture), join(dir, "kit", texture));
  }
  const outside = mkdtempSync(join(tmpdir(), "gltf-image-"));
  context.after(() => rmSync(outside, { recursive: true, force: true }));
  const texture = textures[0];
  const image = join(outside, texture);
  copyFileSync(join("assets/models/viewmodels", texture), image);
  symlinkSync(image, join(dir, "kit", texture));
  const result = run(dir);
  assert.equal(result.status, 1);
  assert.match(result.stdout, /outside the model folder/);
});
