import { deepStrictEqual, ok, rejects, strictEqual } from "node:assert";
import { parse } from "@std/yaml";
import { z } from "zod";
import { CveIgnoreEntrySchema, CveIgnoreSchema } from "./schemas.ts";
import { matchesIgnore, readImageIgnores } from "./trivy-ignore.ts";
import { processTrivyReport, readTrivyReportFromFile } from "./trivy-parse-report.ts";

const osVulnerability = {
  VulnerabilityID: "CVE-2026-40200",
  PkgName: "musl",
  InstalledVersion: "1.2.4_git20230717-r5",
  FixedVersion: "1.2.4_git20230717-r6",
  Severity: "HIGH",
};

const goVulnerability = {
  VulnerabilityID: "CVE-2026-32286",
  PkgName: "github.com/jackc/pgproto3/v2",
  InstalledVersion: "v2.3.3",
  Severity: "HIGH",
  PkgIdentifier: { PURL: "pkg:golang/github.com/jackc/pgproto3/v2@v2.3.3" },
};
const migrationImage = "migrate/migrate:v4.20.1";
const frontendImage = "nginx/nginx-unprivileged:stable-alpine3.24";
const backendImage = "gcr.io/distroless/static-debian12";

Deno.test("parses vulnerabilities from all Trivy result sections", () => {
  const report = {
    Results: [
      { Target: "alpine", Vulnerabilities: [osVulnerability] },
      { Target: "migrate", Vulnerabilities: [goVulnerability] },
      { Target: "empty" },
      { Target: "null", Vulnerabilities: null },
    ],
  };

  deepStrictEqual(processTrivyReport(report), [osVulnerability, goVulnerability]);
  deepStrictEqual(processTrivyReport({ Results: [] }), []);
});

Deno.test("reads reports and rejects malformed vulnerability fields", async () => {
  const path = await Deno.makeTempFile({ suffix: ".json" });
  try {
    await Deno.writeTextFile(path, JSON.stringify({
      Results: [{ Target: "migrate", Vulnerabilities: [goVulnerability] }],
    }));
    deepStrictEqual(await readTrivyReportFromFile(path), [goVulnerability]);

    await Deno.writeTextFile(path, JSON.stringify({
      Results: [{ Target: "migrate", Vulnerabilities: [{ ...goVulnerability, Severity: 3 }] }],
    }));
    await rejects(() => readTrivyReportFromFile(path));
  } finally {
    await Deno.remove(path);
  }
});

Deno.test("gate rejects unignored findings without a fixed version", async () => {
  const path = await Deno.makeTempFile({ suffix: ".json" });
  try {
    await Deno.writeTextFile(path, JSON.stringify({
      Results: [
        { Target: "alpine", Vulnerabilities: [] },
        { Target: "migrate", Vulnerabilities: [goVulnerability] },
      ],
    }));
    const command = new Deno.Command(Deno.execPath(), {
      args: [
        "run",
        "--cached-only",
        "--allow-read",
        new URL("./trivy-gate.ts", import.meta.url).pathname,
        "--trivyreport",
        path,
        "--base_image",
        `${backendImage}@sha256:0123456789abcdef`,
      ],
      stdout: "piped",
      stderr: "piped",
    });
    const result = await command.output();
    const output = new TextDecoder().decode(result.stdout);
    strictEqual(result.code, 1);
    strictEqual(output.includes("CVE-2026-32286"), true);
    strictEqual(output.includes("not in CVE ignore list"), true);
  } finally {
    await Deno.remove(path);
  }
});

Deno.test("gate reports package and fixed-version details for latest base image", async () => {
  const path = await Deno.makeTempFile({ suffix: ".json" });
  const digest = "sha256:0123456789abcdef";
  const server = Deno.serve({
    hostname: "127.0.0.1",
    port: 0,
    onListen: () => {},
  }, () => Response.json({
    images: [{ architecture: "amd64", digest, last_pushed: "2026-12-30" }],
  }));
  try {
    await Deno.writeTextFile(path, JSON.stringify({
      Results: [
        { Target: "alpine", Vulnerabilities: [osVulnerability] },
        { Target: "migrate", Vulnerabilities: [goVulnerability] },
      ],
    }));
    const port = server.addr.port;
    const command = new Deno.Command(Deno.execPath(), {
      args: [
        "run",
        "--cached-only",
        "--allow-read",
        `--allow-net=127.0.0.1:${port}`,
        new URL("./trivy-gate.ts", import.meta.url).pathname,
        "--trivyreport",
        path,
        "--base_image",
        `migrate/migrate:v4.18.3@${digest}`,
        "--registry",
        `http://127.0.0.1:${port}/hub.docker.com`,
      ],
      stdout: "piped",
      stderr: "piped",
    });
    const result = await command.output();
    const output = new TextDecoder().decode(result.stdout);
    const marker = "Found CVEs that require manual intervention: :\n";
    strictEqual(result.code, 1);
    const summaryStart = output.lastIndexOf(marker);
    strictEqual(summaryStart >= 0, true, output);
    const summary = JSON.parse(output.slice(summaryStart + marker.length));
    deepStrictEqual(summary, [
      {
        cve: osVulnerability.VulnerabilityID,
        error: "CVE needs manual investigation. It is not in CVE ignore list",
        package: osVulnerability.PkgName,
        installedVersion: osVulnerability.InstalledVersion,
        fixedVersion: osVulnerability.FixedVersion,
      },
      {
        cve: goVulnerability.VulnerabilityID,
        error: "CVE needs manual investigation. It is not in CVE ignore list",
        package: goVulnerability.PkgName,
        installedVersion: goVulnerability.InstalledVersion,
        fixedVersion: null,
      },
    ]);
  } finally {
    await server.shutdown();
    await Deno.remove(path);
  }
});

Deno.test("image ignores match base image names and package versions, not digest or local tag", async () => {
  const migration = await readImageIgnores(`${migrationImage}@sha256:0123456789abcdef`);
  const frontend = await readImageIgnores(frontendImage);
  const backend = await readImageIgnores(backendImage);
  const scoped = migration.find((entry) => entry.id === goVulnerability.VulnerabilityID);
  ok(scoped);
  strictEqual(backend.some((entry) => entry.id === goVulnerability.VulnerabilityID), false);
  strictEqual(frontend.some((entry) => entry.id === "CVE-2026-124747"), true);
  strictEqual(migration.some((entry) => entry.id === "CVE-2026-124747"), true);
  strictEqual(backend.some((entry) => entry.id === "CVE-2026-124747"), false);
  strictEqual((await readImageIgnores("migrate/migrate:v4.18.3")).length, 0);
  strictEqual(CveIgnoreSchema.safeParse({ vulnerabilities: [{
    id: "CVE-2026-12345", expired_at: "2027-01-30T00:00:00Z", statement: "test",
  }] }).success, false);
  strictEqual(matchesIgnore(scoped, goVulnerability), true);
  strictEqual(matchesIgnore(scoped, {
    ...goVulnerability,
    PkgIdentifier: { PURL: "pkg:golang/github.com/jackc/pgproto3/v2@v2.3.2" },
  }), false);
  strictEqual(matchesIgnore(scoped, { ...goVulnerability, PkgIdentifier: undefined }), false);

  const command = new Deno.Command(Deno.execPath(), {
    args: [
      "run", "--cached-only", "--allow-read",
      new URL("./trivy-ignore.ts", import.meta.url).pathname,
      "--image", `${frontendImage}@sha256:0123456789abcdef`,
    ],
    stdout: "piped",
    stderr: "piped",
  });
  const result = await command.output();
  strictEqual(result.code, 0, new TextDecoder().decode(result.stderr));
  const outputSchema = z.object({
    vulnerabilities: z.array(CveIgnoreEntrySchema.omit({ image: true })),
  });
  const output = outputSchema.parse(parse(new TextDecoder().decode(result.stdout)));
  strictEqual(output.vulnerabilities.some((entry) => entry.id === goVulnerability.VulnerabilityID), false);
  strictEqual(output.vulnerabilities.some((entry) => entry.id === "CVE-2026-124747"), true);
  strictEqual(output.vulnerabilities.every((entry) => !("image" in entry)), true);
});

Deno.test("gate enforces the image, package version, and expiry of a scoped finding", async () => {
  const path = await Deno.makeTempFile({ suffix: ".json" });
  const runGate = async (image: string) => {
    const command = new Deno.Command(Deno.execPath(), {
      args: [
        "run", "--cached-only", "--allow-read",
        new URL("./trivy-gate.ts", import.meta.url).pathname,
        "--trivyreport", path, "--base_image", `${image}@sha256:0123456789abcdef`,
      ],
      stdout: "piped",
      stderr: "piped",
    });
    return await command.output();
  };
  try {
    const scoped = (await readImageIgnores(migrationImage)).find((entry) =>
      entry.id === goVulnerability.VulnerabilityID
    );
    ok(scoped);
    await Deno.writeTextFile(path, JSON.stringify({
      Results: [{ Target: "migrate", Vulnerabilities: [goVulnerability] }],
    }));
    const expectedCode = new Date(scoped.expired_at) > new Date() ? 0 : 1;
    strictEqual((await runGate(migrationImage)).code, expectedCode);
    strictEqual((await runGate(backendImage)).code, 1);

    await Deno.writeTextFile(path, JSON.stringify({
      Results: [{
        Target: "migrate",
        Vulnerabilities: [{
          ...goVulnerability,
          PkgIdentifier: { PURL: "pkg:golang/github.com/jackc/pgproto3/v2@v2.3.2" },
        }],
      }],
    }));
    strictEqual((await runGate(migrationImage)).code, 1);
  } finally {
    await Deno.remove(path);
  }
});
