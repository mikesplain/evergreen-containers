import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import { loadCatalog, publicationMatrix, verificationMatrix } from "../scripts/catalog.mjs";

test("new image candidates are tested but never published before review", () => {
  const catalog = loadCatalog();
  const names = ["homepage"];
  const published = new Set(publicationMatrix(catalog).include.map(({ name }) => name));
  const expectedBudgets = {
    "homepage": 3
  };
  for (const name of names) {
    const image = catalog.images.find((image) => image.name === name);
    assert.equal(image.release.enabled, false);
    assert.equal(image.policy.maxFixableHighCritical, expectedBudgets[name]);
    assert.equal(image.policy.requireNoRegression, true);
    assert.equal(published.has(name), false);
    assert.equal(verificationMatrix(catalog).include.filter((image) => image.name === name).length, 2);
  }
  const homepage = JSON.parse(fs.readFileSync(new URL("../overlays/homepage/package.json", import.meta.url)));
  const nextVersion = homepage.dependencies.next;
  assert.match(nextVersion, /^\d+\.\d+\.\d+$/, "Next.js must be pinned exactly");
  const lock = fs.readFileSync(new URL("../overlays/homepage/pnpm-lock.yaml", import.meta.url), "utf8");
  const lockVersion = nextVersion.replaceAll(".", "\\.");
  assert.match(lock, new RegExp(`next:\\n\\s+specifier: ${lockVersion}\\n\\s+version: ${lockVersion}(?=\\(|\\s|$)`));
  assert.match(lock, /undici@8\.12\.2/);
  assert.match(lock, /'@grpc\/grpc-js@1\.14\.5'/);
  assert.equal(catalog.images.find(({ name }) => name === "flaresolverr").policy.maxFixableHighCritical, 1);
});
