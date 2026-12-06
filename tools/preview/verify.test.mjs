import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, cp, readFile, writeFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { verifyAssets } from "./verify.mjs";
const root = dirname(fileURLToPath(import.meta.url));
const original = resolve(root, "../../CemgSpec/wwwroot/lib/preview/vendor");
for (const name of ["mermaid.js", "THIRD-PARTY-NOTICES.txt", "mermaid.js.gz", "mermaid.js.br", "package-lock.json", "elkjs-source.json"]) {
    test("rejects tampering: " + name, async () => {
        const dir = await mkdtemp(join(tmpdir(), "cemgspec-integrity-"));
        try {
            const vendor = join(dir, "vendor"), lock = join(dir, "package-lock.json");
            await cp(original, vendor, { recursive: true });
            await cp(join(root, "package-lock.json"), lock);
            await cp(join(root, "elkjs-source.json"), join(dir, "elkjs-source.json"));
            await verifyAssets(vendor, lock);
            const file = name === "package-lock.json" || name === "elkjs-source.json" ? join(dir, name) : join(vendor, name);
            const bytes = await readFile(file);
            bytes[0] ^= 1;
            await writeFile(file, bytes);
            await assert.rejects(verifyAssets(vendor, lock));
        } finally { await rm(dir, { recursive: true, force: true }); }
    });
}
