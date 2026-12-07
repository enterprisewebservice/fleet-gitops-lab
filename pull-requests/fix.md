The catalog page runs the library Jinja2 in version 3.1.2. That version has five known vulnerabilities: CVE-2024-22195, CVE-2024-34064, CVE-2024-56201, CVE-2024-56326 and CVE-2025-27516. Version 3.1.6 fixes all five.

**What changes**

One line in `factory/catalog/requirements.txt`. The application's code stays as it is.

**What happens on merge**

1. The software factory rebuilds the image, writes its bill of materials and signs it.
2. A second pipeline waits for the image, verifies its signature, and records the new image in git.
3. OpenShift GitOps rolls the new image out. The catalog page then names version 3.1.6.

Drafted by a coding agent. A person merges.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
