One line changes: the greeting that the second cluster shows.

**What happens on merge**

1. GitHub tells the hub's OpenShift GitOps about the push.
2. The hub hands the new revision to the second cluster.
3. That cluster's own small OpenShift GitOps applies it, and its page shows the new greeting.

Nobody logs in to a cluster.

Drafted by a coding agent. A person merges.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
