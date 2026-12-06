import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { gunzipSync, brotliDecompressSync } from "node:zlib";

const sha256 = data => createHash("sha256").update(data).digest("hex");
export async function verifyAssets(vendor, lockPath) {
    const manifest = JSON.parse(await readFile(join(vendor, "manifest.json"), "utf8"));
    if (sha256(await readFile(lockPath)) !== manifest.lockSha256)
        throw new Error("package-lock.json hash mismatch");
    if (sha256(await readFile(join(vendor, "THIRD-PARTY-NOTICES.txt"))) !== manifest.noticesSha256)
        throw new Error("Third-party notices hash mismatch");
    const provenance = JSON.parse(await readFile(join(dirname(lockPath), "elkjs-source.json"), "utf8"));
    const elkPackage = manifest.packages?.["node_modules/elkjs"];
    if (provenance.package !== "elkjs" || provenance.version !== elkPackage?.version ||
        provenance.tarballIntegrity !== elkPackage?.integrity)
        throw new Error("elkjs provenance does not match bundle metadata");
    const elkInputs = Object.entries(manifest.bundles?.["mermaid.js"]?.sourceInputs ?? {})
        .filter(([path]) => path.startsWith("node_modules/elkjs/"));
    if (elkInputs.length === 0) throw new Error("Missing elkjs source input hashes");
    for (const [path, hash] of elkInputs) {
        if (provenance.verifiedRuntimeFiles?.[path] !== hash)
            throw new Error("elkjs bundle input differs from verified upstream source: " + path);
    }
    for (const name of ["mermaid.js", "highlight.js"]) {
        const expected = manifest.bundles?.[name];
        const bytes = await readFile(join(vendor, name));
        if (!expected || bytes.length !== expected.bytes || sha256(bytes) !== expected.sha256)
            throw new Error(name + " size/hash mismatch");
    }
    for (const name of ["manifest.json", "mermaid.js", "highlight.js", "THIRD-PARTY-NOTICES.txt"]) {
        const bytes = await readFile(join(vendor, name));
        for (const [suffix, decompress] of [[".gz", gunzipSync], [".br", brotliDecompressSync]]) {
            if (!bytes.equals(decompress(await readFile(join(vendor, name + suffix)))))
                throw new Error(name + suffix + " does not match uncompressed bytes");
        }
    }
    return manifest;
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    const root = dirname(fileURLToPath(import.meta.url));
    await verifyAssets(process.argv[2] ?? resolve(root, "../../CemgSpec/wwwroot/lib/preview/vendor"),
        process.argv[3] ?? join(root, "package-lock.json"));
    console.log("Preview integrity verified (lockfile, bundles, notices, gzip and Brotli).");
}
