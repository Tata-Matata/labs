import { parseArgs } from "@std/cli";
import { parse, stringify } from "@std/yaml";
import { CveIgnoreSchema, type CveIgnoreEntry, type Vulnerability } from "./schemas.ts";

export async function readImageIgnores(image: string): Promise<CveIgnoreEntry[]> {
  if (typeof image !== "string" || !image.split("@")[0]) {
    throw new Error("A base image name is required");
  }
  const imageName = image.split("@")[0];

  const file = new URL("./trivyignore.yaml", import.meta.url);
  const ignores = CveIgnoreSchema.parse(parse(await Deno.readTextFile(file)));
  return ignores.vulnerabilities.filter((entry) => entry.image === imageName);
}

export function matchesIgnore(entry: CveIgnoreEntry, vulnerability: Vulnerability): boolean {
  if (entry.id !== vulnerability.VulnerabilityID) return false;
  if (!entry.purls?.length) return true;

  const purl = vulnerability.PkgIdentifier?.PURL;
  if (!purl) return false;
  return entry.purls.some((scope) =>
    purl === scope || purl.startsWith(`${scope}?`) ||
    (!scope.includes("@") && !scope.includes("?") && purl.startsWith(`${scope}@`))
  );
}

if (import.meta.main) {
  const args = parseArgs(Deno.args, { string: ["image"] });
  if (typeof args.image !== "string" || !args.image) {
    throw new Error("An image name is required via --image");
  }
  const ignores = await readImageIgnores(args.image);
  const vulnerabilities = ignores.map(({ image: _image, ...entry }) => entry);
  console.log(stringify({ vulnerabilities }));
}
