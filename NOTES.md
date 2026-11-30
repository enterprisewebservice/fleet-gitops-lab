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
- **Salamander's own 51 applications.** Same sync and health as in the snapshot taken before
  the first change.

## Things to know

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
- **Never let the add-on's placement select the hub.** The add-on enforces an ArgoCD resource
  on every cluster it selects. `hub/21-placement-spokes.yaml` keeps the hub out twice: by the
  cluster set and by a rule.
- **The Argo CD Agent way is not built.** It is a Technology Preview in ACM 2.16 and released
  from 2.17. Its setup switches off the application controller of the hub's Argo CD, which on
  salamander runs 51 applications.

## Undo, newest first

```bash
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
