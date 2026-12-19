import test from "node:test";
import assert from "node:assert/strict";

import { nextTheme, resolveTheme, THEME_KEY } from "../assets/theme.js";

test("stored theme overrides the system preference", () => {
  assert.equal(resolveTheme("light", true), "light");
  assert.equal(resolveTheme("dark", false), "dark");
});

test("system preference is used when there is no stored theme", () => {
  assert.equal(resolveTheme(null, true), "dark");
  assert.equal(resolveTheme(null, false), "light");
  assert.equal(resolveTheme("unexpected", true), "dark");
});

test("theme toggle is deterministic and uses the versioned storage key", () => {
  assert.equal(nextTheme("light"), "dark");
  assert.equal(nextTheme("dark"), "light");
  assert.equal(THEME_KEY, "steering-llms-theme");
});
