#!/bin/bash
set -euo pipefail

# Optional environment: POD_NAME, IMAGE, NAMESPACE, SERVICE_ACCOUNT, NODE_NAME

POD_NAME="${POD_NAME:-devcontainer-$(date +%s)}"
IMAGE="${IMAGE:-ghcr.io/kim-tae-kyung/code-devcontainer:latest}"

echo "Creating pod $POD_NAME..."

# Codex's bwrap sandbox creates a user namespace and mounts /proc: keep
# hostUsers, seccomp and procMount together.
# https://kubernetes.io/docs/concepts/workloads/pods/user-namespaces/
# https://kubernetes.io/docs/tasks/configure-pod-container/security-context/#proc-access
# The container entry repeats name, image and pull policy because the override
# replaces the whole list.
OVERRIDES=$(jq -n \
    --arg name "$POD_NAME" \
    --arg image "$IMAGE" \
    --arg sa "${SERVICE_ACCOUNT:-}" \
    --arg node "${NODE_NAME:-}" \
    '{spec: {shareProcessNamespace: true, hostUsers: false,
        containers: [{name: $name, image: $image, imagePullPolicy: "Always",
            securityContext: {seccompProfile: {type: "Unconfined"}, procMount: "Unmasked"}}],
        tolerations: [
        {key: "node-role.kubernetes.io/control-plane", operator: "Exists", effect: "NoSchedule"}
    ]}}
    * (if $sa != "" then {spec: {serviceAccountName: $sa}} else {} end)
    * (if $node != "" then {spec: {nodeName: $node}} else {} end)')

namespace_flag="${NAMESPACE:+--namespace=$NAMESPACE}"

# Always: `latest` is a mutable tag.
kubectl run "$POD_NAME" \
    --image="$IMAGE" \
    --image-pull-policy=Always \
    ${namespace_flag:+"$namespace_flag"} \
    --overrides="$OVERRIDES"

echo "Waiting for pod to be ready..."
kubectl wait --for=condition=Ready "pod/$POD_NAME" ${namespace_flag:+"$namespace_flag"} --timeout=30m

if [ -d "${HOME}/.ssh" ]; then
    echo "Copying SSH configuration and keys..."
    kubectl exec "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- install -d -m 700 /home/node/.ssh
    # Copy into the parent so an existing .ssh directory is merged, not nested.
    kubectl cp "${HOME}/.ssh" "${POD_NAME}:/home/node/" ${namespace_flag:+"$namespace_flag"}
    kubectl exec "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'find /home/node/.ssh -type d -exec chmod 700 {} + && find /home/node/.ssh -type f -exec chmod 600 {} +'
fi

if [ -f "${HOME}/.gitconfig" ]; then
    echo "Copying Git configuration..."
    # Stream the contents so a dotfiles symlink also becomes a usable file.
    kubectl exec -i "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'umask 077; cat > /home/node/.gitconfig' < "${HOME}/.gitconfig"
    kubectl exec "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- chmod 600 /home/node/.gitconfig
fi

gh_hosts="${GH_CONFIG_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/gh}/hosts.yml"
if [ -f "$gh_hosts" ]; then
    echo "Copying GitHub CLI authentication..."
    # Reuse the host's token; signing in inside the Pod would issue a new one.
    kubectl exec -i "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'umask 077; mkdir -p /home/node/.config/gh && cat > /home/node/.config/gh/hosts.yml' < "$gh_hosts"
    # Git keeps the copied .gitconfig's helpers until gh takes over its hosts.
    kubectl exec "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'if gh auth token >/dev/null 2>&1; then gh auth setup-git;
        else echo "gh has no token: run gh auth login, then gh auth setup-git"; fi'
fi

glab_config="${GLAB_CONFIG_DIR:-${HOME}/.config/glab-cli}/config.yml"
if [ -f "$glab_config" ]; then
    echo "Copying GitLab CLI configuration..."
    kubectl exec -i "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'umask 077; mkdir -p /home/node/.config/glab-cli && cat > /home/node/.config/glab-cli/config.yml' < "$glab_config"
    # glab has no setup-git; write the same entries gh writes, for the default host.
    kubectl exec "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- sh -c \
        'host=$(glab config get host) && key="credential.https://$host.helper" &&
        if glab auth status --hostname "$host" >/dev/null 2>&1; then
            git config --global --replace-all "$key" "" &&
            git config --global --add "$key" "!$(command -v glab) auth git-credential"
        else echo "glab has no token for $host: run glab auth login --hostname $host"; fi'
fi

# kubectl exec does not forward TERM_PROGRAM, which Herdr uses for notifications.
echo "Done!"
printf 'Connect:'
printf ' %q' kubectl exec -it "$POD_NAME" ${namespace_flag:+"$namespace_flag"} -- \
    ${TERM_PROGRAM:+env "TERM_PROGRAM=$TERM_PROGRAM"} herdr
printf '\n'
