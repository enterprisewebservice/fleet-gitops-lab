# Central OpenShift GitOps for two clusters: what is built and what was measured

State on 29 November 2026 (evening, US Central).

## The pattern

Salamander is the hub: Red Hat Advanced Cluster Management 2.16.7 and the central
OpenShift GitOps 1.22.4. The OpenShift 5 cluster (ocp1, OpenShift 5.0.1) is a managed cluster.
An application is written once, on the hub. ACM carries it to the managed cluster, and that
cluster's own small OpenShift GitOps pulls from git and syncs. Red Hat's name for this:
the ManifestWork-based pull model, with the OpenShift GitOps add-on.

```
git ──────────────────────────────────────────────┐
                                                  │ pull
salamander (hub)                                  ▼
  ApplicationSet ──► Application ──► ManifestWork ──► ocp1: Application
  (central OpenShift GitOps)        (ACM)            (small OpenShift GitOps, installed by ACM)
        ▲                                                   │
        └────────── summary: synced, healthy ◄──────────────┘
```

## Files

| File | Cluster | What it does |
|---|---|---|
| `hub/00-clusterset.yaml` | salamander | cluster set `gitops-fleet`, without the hub in it |
| `hub/10-managedcluster-ocp1.yaml` | salamander | ocp1 as a managed cluster, with its add-ons |
| `import-ocp1.sh` | both | the manual import: salamander's import files applied on ocp1 |
| `hub/20-gitops-binding.yaml` | salamander | lets placements in `openshift-gitops` use the set |
| `hub/21-placement-spokes.yaml` | salamander | which clusters get the add-on: the set, never the hub |
| `hub/22-gitopscluster.yaml` | salamander | switches the OpenShift GitOps add-on on |
| `hub/30-placement-apps.yaml` | salamander | which clusters receive applications |
| `hub/35-appset-sample.yaml` | salamander | first delivery: Red Hat's public sample `helloworld` |
| `hub/40-appset-hello.yaml` | salamander | one ApplicationSet for both clusters: our own test application |
| `apps/hello/` | git source | the test application, one overlay per cluster |
| `hub/31-placement-agents.yaml` | salamander | which clusters receive agent requests: those labelled `agent-sandbox=openshell` |
| `hub/50-app-agent-requests.yaml` | salamander | an ordinary application: the hub itself applies every file in `hub/agents` |
| `hub/agents/<name>.yaml` | git source | one ApplicationSet per agent: where that agent goes |
| `apps/agents/base/` | git source | one agent request: script, sandbox policy and the Job that carries it out |
| `apps/agents/overlays/<name>/` | git source | one folder per agent: what runs on the managed cluster |
| `devhub/openshell-agent/` | git source | the Developer Hub template: a form that opens a pull request with the two files of a hire |
| `devhub/register.sh` | salamander | registers the template in Developer Hub as a catalog location, and removes it |
| `hub/webhook.sh` | GitHub and salamander | the webhook: GitHub tells the hub about every push to this repository |

## Measured

- **Import.** ocp1 joined and is available; salamander shows it as OpenShift 5.0.1, Kubernetes
  1.36.5. Eight add-ons run on it. This is outside the ACM 2.16 support matrix, which lists
  OpenShift 4.19 to 4.22 for managed clusters.
- **What the add-on installed on ocp1.** The OpenShift GitOps operator 1.22.4 (Subscription in
  `openshift-operators`, default instance switched off) and one Argo CD instance,
  `openshift-gitops/acm-openshift-gitops`, with three pods: application controller, repository
  server, Redis. No web page, no sign-in service, no ApplicationSet controller.
- **What the add-on created on salamander.** In `openshift-gitops`: two ConfigMaps
  (`acm-placement`, `acm-placementrule`), one Role and RoleBinding for the ApplicationSet
  controller, one cluster secret for ocp1, and the Policy `gitops-fleet-argocd-policy`, which
  reaches ocp1 only. The central ArgoCD resource was not changed (generation 85 before and after).
- **First delivery.** `fleet-sample` wrote the Application `ocp1-fleet-sample` on the hub. ACM
  carried it in the ManifestWork `ocp1-fleet-sample-6f6a2`. On ocp1 it became Synced and
  Healthy; the pod runs under `restricted-v2`. About a minute later the hub's summary
  (`MulticlusterApplicationSetReport fleet-sample`) showed 1 cluster, synced 1, healthy 1.
- **Second delivery, both clusters.** `fleet-hello` wrote two Applications: `ocp1-fleet-hello`
  (pull, synced on ocp1 by its small instance) and `local-cluster-fleet-hello` (synced on
  salamander by the central instance). Both Synced and Healthy. Each cluster's page
  answers with its own text, from its own overlay. On salamander the pod runs on a worker.
- **Third delivery, an agent.** The folder `apps/agents/overlays/scout` became the Application
  `ocp1-agent-scout`. On ocp1 its Job asked OpenShell for the sandbox, added the one network
  rule for the model, set the model and then asked the agent a question. It answered
  `AGENT_OK`, and only then did the request count as done. OpenShift AI on ocp1 lists it under
  AI hub > Agents > Deployments, project OpenShell: `default--scout`, Sandboxed, Ready.
- **Fourth delivery, a hire from Developer Hub.** The template `openshell-agent` ran in
  salamander's Developer Hub for the name `pilot` and opened pull request 2 in 7 seconds,
  with two files: `apps/agents/overlays/pilot/kustomization.yaml` and `hub/agents/pilot.yaml`.
  The run went through Developer Hub's scaffolder API with a service token, the same backend
  the form calls. The form page itself was not opened in a browser: that needs a sign-in.
  After the merge the hub applied the ApplicationSet `fleet-agent-pilot` 3 minutes 47 seconds
  later, at its next look at git. Within the same second the application was on ocp1 and its
  Job started. 2 minutes 10 seconds later the agent had answered `AGENT_OK`. From merge to
  running agent: 5 minutes 55 seconds. The hub then showed both agents, `ocp1-agent-scout`
  and `ocp1-agent-pilot`, each with its own summary: 1 cluster, synced 1, healthy 1.
- **The webhook.** Since 30 November 2026, 04:35 UTC, GitHub calls the hub's OpenShift GitOps
  on every push to this repository. Measured after a plain push: GitHub's call arrived 1
  second later, the hub's applications had the commit after 2 seconds, and the applications
  on ocp1 after 3 seconds. Without the webhook ocp1 once needed 5 minutes 43 seconds for a
  commit. Measured for a hire, pull request 3: merge at 04:37:45, the agent's Job on ocp1
  started at 04:37:50 and the agent had answered at 04:40:00. From merge to running agent:
  2 minutes 15 seconds, down from 5 minutes 55 seconds. Removing an agent's two files took
  its ApplicationSet, both applications and its request objects away within 3 seconds of
  the push; the sandbox stayed.
- **Salamander's own 51 applications.** 50 have the same sync and health as in the snapshot
  taken before the first change. The 51st, `price-check-api`, was retired during the evening
  by a commit in its own repository, not by this lab. The central ArgoCD resource is at the
  same generation as before.

## Things to know

- **A generator and ManifestWork do different jobs.** The generator in an ApplicationSet
  writes the list: one Application object per cluster. It never touches a cluster. Somebody
  then has to act on each Application. Push: the hub's OpenShift GitOps logs in to the
  cluster and applies the resources. Pull: ManifestWork carries the Application to the
  cluster and that cluster's own OpenShift GitOps applies it. Red Hat's guide for ACM 2.16
  uses the same ApplicationSet, with a placement in the generator, for both; push is the
  default and the pull label and annotations in the template switch to pull. The evening's
  mistake shows the split: the generator had written `ocp1-fleet-hello`, the pull label was
  missing, and so the hub applied it itself.
- **Two separate questions.** Which clusters get the application: a generator answers that,
  and the lab uses Argo CD's Cluster Decision Resource generator (`clusterDecisionResource`),
  which reads ACM's placement decision. Who applies it on the cluster: push or pull answers
  that, and ManifestWork exists only in pull. ManifestWork itself is always fetched by the
  managed cluster's agent; ocp1 holds a login for the hub, the hub holds none for ocp1.
  Tested on 30 November 2026, 05:02 UTC: the sample ApplicationSet with Argo CD's cluster
  generator (`clusters`) in place of the placement-based one, nothing else changed.
  ManifestWork carried its application to ocp1 all the same: synced and healthy after 3
  seconds, nothing on the hub. Removed again.
- **The hub's own copy lags.** In the central OpenShift GitOps the Application for a managed
  cluster first shows sync Unknown and health Unknown: the annotation
  `argocd.argoproj.io/skip-reconcile` tells the hub not to touch it. About a minute later
  ACM writes the managed cluster's sync and health onto it. There is no resource tree and
  no log view for it on the hub; that is what the Argo CD Agent way adds.
- **Mind the indentation of the generator's template.** In `hub/40-appset-hello.yaml` the
  pull label and annotations sit in a template INSIDE `clusterDecisionResource`. One level
  further out the cluster drops the block without a word, the Application comes out as an
  ordinary one, and the hub syncs it onto itself. It happened once here, for about a minute.
  Check with `oc apply --dry-run=server -o yaml` that the block survives.
- **Rights of the small instance.** Its controller may read everything on ocp1 and may write
  namespaces, RBAC, operators and cluster configuration, the operator's default for an
  instance in `openshift-gitops`. It may deploy into a namespace only when the namespace
  carries the label `argocd.argoproj.io/managed-by: openshift-gitops`. Red Hat's guide shows
  a cluster-admin binding as the quick way and says to use least privilege in production.
- **An agent request is a Job, not an object.** OpenShell has no resource you could write into
  git for one sandbox: the sandbox comes from a request to OpenShell's gateway. So git carries
  the request, and a Job runs OpenShell's command line tool with the gateway's client
  certificate. Removing an agent's two files removes its applications and its request
  objects on the managed cluster. It does not stop the sandbox yet.
- **The small instance needs the namespace handed to it.** The agent request runs in the
  namespace `openshell` on ocp1, which carries the label
  `argocd.argoproj.io/managed-by: openshift-gitops` for that reason.
- **One ApplicationSet, at most one application per cluster.** With the ManifestWork-based
  pull model ACM hands back one status per ApplicationSet and cluster. The first version
  here had one ApplicationSet that made an application per agent folder. With two agents on
  ocp1 both ran, but the hub showed a status for one of them only, and the summary counted
  one cluster. ACM's source says the same for 2.16, 2.17 and main: the status is stored
  under ApplicationSet and cluster (stolostron/multicloud-integrations,
  `multiclusterStatusAggregation_controller.go`). So every agent has its own ApplicationSet,
  and the hub applies those from git with an ordinary application.
- **Why a merge can take minutes to show.** Two built-in intervals of OpenShift GitOps add
  up. The application controller compares each application with git every 120 seconds plus
  up to 60 seconds of spread. And the repository server remembers for 3 minutes which commit
  a branch points to, for every application on that repository. Measured on the fourth
  delivery, from the controller's log: merge at 04:11:24 UTC. The refresh at 04:12:24 did not
  see it; another application on this repository had asked 20 seconds before the merge, so
  the remembered commit was still good for 3 minutes. The refresh at 04:15:08 saw the merge
  and the sync was done 3 seconds later. A refresh somebody asks for skips the memory: the
  Refresh button on `fleet-agent-requests` in the hub's OpenShift GitOps, or
  `oc annotate applications.argoproj.io fleet-agent-requests -n openshift-gitops argocd.argoproj.io/refresh=normal --overwrite`.
  Measured with the command: a commit pushed one second earlier was synced 2 seconds later.
  The webhook below asks for exactly that refresh on every push.
- **How the webhook works.** GitHub half: in the repository's settings, one webhook for
  pushes to `https://<the hub's OpenShift GitOps>/api/webhook`. Hub half: the key
  `webhook.github.secret` in the Secret `argocd-secret`. On a push GitHub sends a description
  of it, signed with the shared secret. OpenShift GitOps checks the signature, looks up which
  applications read that repository and branch, and asks for a refresh of each. It never
  takes content from the call: it still pulls from git. A call without a valid signature is
  answered with 400, tested. A lost call costs nothing but time, the scheduled look still
  happens.
- **One webhook on the hub also reaches the managed cluster.** For an application that is
  carried to ocp1 the hub cannot refresh anything itself. ACM passes the refresh request on
  to ocp1's copy and then removes it from the hub's copy, so nothing loops. GitHub never
  needs to reach ocp1.
- **What the webhook covers.** Pushes to this one repository, so the applications that read
  it: two on the hub and those carried to ocp1. Since 30 November 2026, 04:51 UTC, the
  repository `enterprisewebservice/agent-office` has the same webhook
  (`REPO=enterprisewebservice/agent-office ./hub/webhook.sh`); 33 of salamander's 54
  applications read it. GitHub's test call was answered with 200. Checked before: the hub
  compares at most 20 applications at once, and its repository server peaked at 195 Mi of
  its 1024 Mi in the week before, 84 Mi around a commit that re-rendered all 33. An Argo CD instance has one shared secret
  for all GitHub repositories, so `hub/webhook.sh` reuses it; another repository gets its
  webhook with `REPO=owner/name ./hub/webhook.sh`. Not covered by any webhook of this kind:
  Helm chart repositories, and ApplicationSets that list repositories through the GitHub
  API. When the shared secret is first set the OpenShift GitOps server reloads itself: its
  page is away for about a second, no pod restarts.
- **On ACM 2.16 the hub can show Progressing for a healthy application.** Before ACM writes
  Healthy onto the hub's copy it writes Progressing, and when nothing in the status changed
  it then skips the second write. The copy stays on Progressing until the next change, for
  example the next commit. Seen here on `ocp1-agent-scout` right after the second agent
  arrived, because every agent's summary lists the objects of the shared namespace
  `openshell`: Progressing from 04:15:35 to 04:25:47 UTC, cleared when ocp1 reported the
  next commit. The managed cluster and the summary
  (`oc get multiclusterapplicationsetreports -n openshift-gitops`) say Healthy throughout.
  Corrected in ACM's source for 2.17 (stolostron/multicloud-integrations, commit 04e9dab9,
  15 October 2026), not in the 2.16 branch.
- **The form asks, the merge approves.** The Developer Hub template has no access to a
  cluster. It opens a pull request with Developer Hub's GitHub token, so the pull request's
  author is that token's account, and the commit carries the Developer Hub user's name with
  a no-reply address. Closing the pull request declines the hire and nothing reaches a
  cluster.
- **Who sees the template.** In salamander's Developer Hub the role of the public workshop's
  attendees may read one template only, the workshop's own. This one shows for the
  administrator.
- **Delete the branch with the merge.** The pull request comes from the branch
  `hire-<name>`. While that branch exists the same name cannot be requested again: the
  template stops at its second step.
- **A change to the template is a git push.** Developer Hub reads the template again on its
  own schedule, or at once with `./devhub/register.sh refresh`.
- **Never let the add-on's placement select the hub.** The add-on enforces an ArgoCD resource
  on every cluster it selects. `hub/21-placement-spokes.yaml` keeps the hub out twice: by the
  cluster set and by a rule.
- **The Argo CD Agent way is not built.** It is a Technology Preview in ACM 2.16 and released
  from 2.17. Its setup switches off the application controller of the hub's Argo CD, which on
  salamander runs 51 applications.

## Three pieces added on 6 December 2026

**The storage application** (`apps/storage`, `hub/32-placement-storage.yaml`, `hub/41-appset-storage.yaml`).
One volume claim and a small page in the project `fleet-storage`. The storage class is the one line
that differs between clusters, and each cluster's overlay sets it. The hub always has its copy. A
cluster of the set `gitops-fleet` receives the application when it carries the label `baseline=on`.

- Hub copy: Synced and Healthy 9 s after the ApplicationSet was applied, claim Bound on
  `ocs-storagecluster-ceph-rbd`.
- `oc label managedcluster ocp1 baseline=on`: the application was on the hub after 2 s and the
  project on ocp1 after 3 s.
- The claim on ocp1 stayed Pending. The storage class `lvms-vg1` binds when a pod uses the claim,
  and the pod could not be scheduled: ocp1's single node ran 250 pods of 250 allowed
  ("Too many pods"). Not a fault of the lab. The label is off again.
- `oc label managedcluster ocp1 baseline-`: application and project gone after 15 s.

**The shop and the visitor** (`apps/shop`, `apps/visitor`, `hub/42-appset-shop.yaml`). Three small
services in the project `fleet-shop` and one pod in another project that probes them. Hub only.
Both Synced and Healthy 8 s after the ApplicationSet was applied.

- Without rules: the shop's page shows both of its connections as ok, and the visitor's page
  shows web, api and database as open.
- The rules are five network policies, drafted from the shop's manifests and staged in
  `pull-requests/rules/`. Merging their pull request: five policies in the project and all three
  visitor lines blocked after 12 s, the shop's page still ok, the route still answers 200.
- Taking them off again: visitor open after 11 s.
- The router on salamander runs on the host network. The label `network.openshift.io/policy-group:
  ingress` is on both `openshift-ingress` and `openshift-host-network`, so one selector covers it.
- `roxctl netpol generate` and `roxctl netpol connectivity map` print a deprecation notice in
  roxctl 5.0.1. The rules here were not made with them.

**The pull request helper** (`pull-requests/prepare.sh`). `greeting` and `rules` open the two pull
requests that are merged live, `greeting-reset` and `rules-reset` put main back, `status` shows
where things stand. Merging the greeting: the hub's deployment held the new text after 10 s and the
page showed it after 17 s. A local commit made before pulling a merge needs
`git pull --rebase origin main` first.

**Drift repair**, on the route of `fleet-hello` on the hub: deleted four times, back after 0, 0 and
3 s in three runs and after more than 30 s in the first.

## The catalog and the software factory, added on 6 December 2026

`factory/catalog` is a small page with one pinned library, Jinja2. Two pipelines in `.tekton`
start when a push to main changes that folder. They run in the project `default-tenant` on
salamander, because `hub/50-pac-repository.yaml` registers this repository with Pipelines as Code
there and the organisation's GitHub app delivers the events.

- `catalog-build` is Konflux's docker-build pipeline: init, clone-repository,
  prefetch-dependencies, build-container (which also writes the bill of materials),
  build-image-index, apply-tags, push-dockerfile. Its checks are skipped, as in the lab's other
  builds. Tekton Chains signs the image. The image goes to the lab's registry as
  `deanpeterson/fleet-catalog:<commit>`.
- `catalog-promote` waits for that image, verifies its signature with `factory/keys/chains.pub`
  (cosign, no transparency log), and records the digest in `apps/catalog/base/deployment.yaml`
  with a commit by `software-factory`. That commit changes only `apps/catalog`, so it starts no
  further build.
- `hub/43-appset-catalog.yaml` deploys `apps/catalog/base` on the hub. The page runs in the
  project `agent-office`, because that project holds the pull secret for the lab's registry.
  The application manages a Deployment, a Service and a Route there, and not the project.

Measured:

- First build and promotion: both runs started 3 s after the push and both were finished after
  2 minutes 32 seconds.
- The fix, `Jinja2==3.1.2` to `3.1.6` (five known vulnerabilities fewer, OSV, 6 Dec 2026): both
  runs started 3 s after the merge, the promotion had verified and committed after 146 s, and the
  page named 3.1.6 after 152 s.
- Back to 3.1.2 with `pull-requests/prepare.sh fix-reset`: the page named 3.1.2 after 144 s.
- The promotion finishes before the build run's last two tasks do: the image and its signature
  exist as soon as build-container is done.
- The image `quay.io/konflux-ci/appstudio-utils` carries cosign 2.4.1, skopeo, jq, git, oras and
  curl, and a task there finds the registry credentials of the `pipeline` service account in
  `$HOME/.docker/config.json`.
- Nothing here checks a signature at admission. That needs a signature integration in Red Hat
  Advanced Cluster Security, which was not set up when this was written.

## Undo, newest first

```bash
./hub/webhook.sh undo
./hub/webhook.sh forget
./devhub/register.sh undo
oc delete -f hub/50-app-agent-requests.yaml
oc delete -f hub/31-placement-agents.yaml
oc delete -f hub/43-appset-catalog.yaml
oc delete -f hub/50-pac-repository.yaml
oc label managedcluster ocp1 baseline-
oc delete -f hub/42-appset-shop.yaml
oc delete -f hub/41-appset-storage.yaml -f hub/32-placement-storage.yaml
oc delete -f hub/40-appset-hello.yaml
oc delete -f hub/35-appset-sample.yaml
oc delete -f hub/30-placement-apps.yaml
oc delete -f hub/22-gitopscluster.yaml
oc delete managedclusteraddon gitops-addon -n ocp1
oc delete -f hub/21-placement-spokes.yaml -f hub/20-gitops-binding.yaml
./import-ocp1.sh undo
oc delete -f hub/00-clusterset.yaml
```

All of these run against salamander. ACM removes its agent and the small OpenShift GitOps
from ocp1 when the add-on and the managed cluster go.
