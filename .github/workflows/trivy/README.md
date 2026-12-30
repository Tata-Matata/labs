# Trivy file scan vs Trivy image scan

We have jobs in the pipeline that scan

- frontend source directories
- backend source directories
- frontend image
- backend image


## Filesystem scan (trivy fs)

Can detect:


- Vulnerable dependencies: 	A vulnerable version of a Go module
- Vulnerable npm packages:	A vulnerable version of zod
- Misconfigurations:	Certain insecure configuration files
- Secrets:	Accidentally committed API keys or credentials
- License issues	Depending on your configuration


It can detect vulnerable dependencies without requiring to build a Docker image.

## Image scan (trivy image)

Detects:

- OS package vulnerabilities:	Vulnerable Alpine packages
- Application dependencies:	Vulnerable npm or Go dependencies included in the image
- Image configuration:	Certain container configuration issues
- Embedded binaries:	Vulnerable software included in the image


It tells you what is actually shipped in your container.

## Why both matter: Example

- trivy fs scans your package-lock.json.
- trivy image scans the resulting Nginx image.
  
Suppose **package.json** contains a vulnerable npm dependency.

However, your Dockerfile uses a multi-stage build, and the final Nginx image only contains the compiled Angular application.

Depending on the dependency and build process, that vulnerable package might not be present in the final image.

The filesystem scan can still identify it.

The reverse is also true: your filesystem scan won't necessarily detect an Alpine vulnerability introduced by your Nginx base image.

The image gate checks vulnerabilities in every Trivy result section, including
OS packages and language-specific binaries. A finding without `FixedVersion`
is not considered fixed: it still requires a valid ignore entry or the gate
fails for manual investigation. The gate's results include the affected
package, installed version, and fixed version reported by Trivy; a fixed
package version does not necessarily mean the current base image includes it.

Each image ignore entry requires `image`, matching the CI base-image reference
without its digest (for example `migrate/migrate:v4.20.1`). CI filters the
ignore file by base image before passing it to Trivy; the gate uses the same
`--base_image` value, ignoring the digest when matching. When an entry has
`purls`, the gate also requires a matching package URL; a missing package URL
does not match. The filesystem scan does not use this ignore file.

The migration image exceptions apply only to the listed package versions and
expire on 2027-01-30. Review the upstream release and rescan before renewing
them; a fixed package version or a change on upstream master does not prove a
released image contains the fix.