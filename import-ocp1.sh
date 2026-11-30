#!/bin/bash
# Joins the OpenShift 5 cluster (ocp1) to salamander's ACM, the manual way of the ACM guide
# (2.16, Clusters, 1.19.9): salamander generates two files, they are applied on ocp1.
# The files go straight from one cluster to the other. Nothing is written to disk or printed:
# import.yaml carries the login ocp1 uses to register, and a copy of the pull secret.
#
#   import-ocp1.sh        join
#   import-ocp1.sh undo   detach: delete the ManagedCluster on salamander (ACM then removes its agent from ocp1)
set -eu
HUB_DOMAIN=apps.salamander.aimlworkbench.com
SPOKE_DOMAIN=apps.ocp1.kflowtech.com
KC1=${OCP1_KUBECONFIG:-$HOME/.kube/ocp1-kflowtech.kubeconfig}

# Both logins are checked by the cluster's own address before anything is applied.
[ "$(oc get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')" = "$HUB_DOMAIN" ] || { echo "The default login is not salamander. Nothing changed."; exit 1; }
[ "$(oc --kubeconfig "$KC1" get ingresses.config.openshift.io cluster -o jsonpath='{.spec.domain}')" = "$SPOKE_DOMAIN" ] || { echo "The second kubeconfig is not ocp1. Nothing changed."; exit 1; }

if [ "${1:-on}" = "undo" ]; then
  oc delete managedcluster ocp1 --wait=false
  exit 0
fi

oc get secret ocp1-import -n ocp1 >/dev/null || { echo "salamander has not generated the import files yet. Apply hub/10-managedcluster-ocp1.yaml first."; exit 1; }
oc get secret ocp1-import -n ocp1 -o jsonpath='{.data.crds\.yaml}' | base64 -d | oc --kubeconfig "$KC1" apply -f - | tail -2
oc get secret ocp1-import -n ocp1 -o jsonpath='{.data.import\.yaml}' | base64 -d | oc --kubeconfig "$KC1" apply -f - | sed -E 's/^(secret\/[^ ]+).*/\1 applied/' | tail -12
