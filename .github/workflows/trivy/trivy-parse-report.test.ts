import { deepStrictEqual, rejects, strictEqual } from "node:assert";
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
};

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
