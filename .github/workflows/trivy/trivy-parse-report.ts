import {
  TrivyReportSchema,
  type Vulnerability,
} from "./schemas.ts";

export function processTrivyReport(data: unknown): Vulnerability[] {
  const report = TrivyReportSchema.parse(data);
  return report.Results.flatMap((result) => result.Vulnerabilities ?? []);
}

export async function readTrivyReportFromFile(filePath: string): Promise<Vulnerability[]> {
  const exists = await Deno.statSync(filePath).isFile;

  if(!exists){
    throw new Error(`Failed to find Trivy report ${filePath}`)
  }

  console.log(`Parsing Trivy report ${filePath}`);

  const rawContent = await Deno.readTextFile(filePath);
  const jsonData = JSON.parse(rawContent);

  return processTrivyReport(jsonData);
}
