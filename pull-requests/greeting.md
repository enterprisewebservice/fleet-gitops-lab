One line changes: the greeting that the hub's hello page shows.

**What happens on merge**

1. GitHub tells the hub's OpenShift GitOps about the push.
2. OpenShift GitOps compares git with the cluster and finds one difference.
3. It applies the difference, and the page shows the new greeting.

Nobody logs in to the cluster.

Drafted by a coding agent. A person merges.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
