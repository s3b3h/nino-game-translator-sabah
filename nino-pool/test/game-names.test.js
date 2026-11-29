import { test } from "node:test";
import assert from "node:assert/strict";
import { gameLabel, mergeGames } from "../src/game-names.js";

test("GTA 6'nın bütün kimlikleri tek ad", () => {
  for (const id of ["gta-6", "gta6", "gta-vi", "grand-theft-auto-vi"]) assert.equal(gameLabel(id), "GTA 6");
  assert.equal(gameLabel("gta-v"), "GTA 5");
  assert.equal(gameLabel("call-of-duty-modern-warfare-2019"), "Call Of Duty Modern Warfare 2019");
  assert.equal(gameLabel(null), null);
});

test("aynı oyun birleşir, bilinmeyen ayrı kalır", () => {
  const out = mergeGames([{ game: "gta-6", n: 62 }, { game: "grand-theft-auto-vi", n: 39 }, { game: null, n: 13 }, { game: "gta-v", n: 18 }], ["n"], 8);
  assert.deepEqual(out, [{ game: "GTA 6", n: 101 }, { game: "GTA 5", n: 18 }, { game: null, n: 13 }]);
});
