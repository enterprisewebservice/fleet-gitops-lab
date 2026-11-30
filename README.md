# Central OpenShift GitOps for two clusters

Salamander is the hub: Red Hat Advanced Cluster Management and the central OpenShift GitOps.
The OpenShift 5 cluster (ocp1) is a managed cluster. Applications are written once, on the
hub, and every cluster syncs its own copy.

Agents are hired the same way. A form in Developer Hub on the hub opens a pull request with
two files: the agent's request and where it goes. Merging it is the approval, and the agent
starts in an OpenShell sandbox on the OpenShift 5 cluster: `devhub/openshell-agent`.

What is built, what was measured and how to undo it: `NOTES.md`.
