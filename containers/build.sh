#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
out=$here/out
builder=genomics/guix-builder
prefix=genomics
volumes=${GUIX_VOLUMES:-rnaseq-guix}
uid=$(id -u)
gid=$(id -g)

formats=${PACK_FORMATS:-docker squashfs}

tools=("$@")
if [[ ${#tools[@]} -eq 0 ]]; then
  for m in "$here"/manifests/*.scm; do
    tools+=("$(basename "$m" .scm)")
  done
fi

mkdir -p "$out"
docker build -t "$builder" "$here/guix"

run() {
  docker run --rm \
    --security-opt seccomp=unconfined \
    -v "$volumes-gnu":/gnu \
    -v "$volumes-var":/var/guix \
    -v "$volumes-cache":/root/.cache/guix \
    -v "$volumes-log":/var/log/guix \
    -v "$here":/src \
    -w /src \
    "$builder" "$@"
}

guix() {
  run guix time-machine -C /src/channels.scm -- "$@"
}

export_store_file() {
  local store_path=$1 dest=$2
  run sh -c "cp --no-preserve=mode,ownership '$store_path' '/src/out/$dest' && chown $uid:$gid '/src/out/$dest'"
}

docker_cfg=$here/docker.config
singularity_cfg=$here/singularity.config

for tool in "${tools[@]}"; do
  pkg=$tool
  if ! guix package -L /src/packages --show="$pkg" >/dev/null 2>&1; then
    pkg=$(grep -o '"[^"]*"' "$here/manifests/$tool.scm" | head -n 1 | tr -d '"')
  fi
  version=$(guix package -L /src/packages --show="$pkg" | awk '$1 == "version:" && !v { v = $2 } END { print v }')
  echo "[info] $tool $version"

  symlinks=(-S /bin=bin)
  if grep -q '"font-' "$here/manifests/$tool.scm"; then
    symlinks+=(-S /run/current-system/profile/share/fonts=share/fonts)
  fi
  if grep -q '"nss-certs"' "$here/manifests/$tool.scm"; then
    symlinks+=(-S /etc/ssl=etc/ssl)
  fi

  if [[ " $formats " == *" squashfs "* ]]; then
    squashfs=$(guix pack -L /src/packages -f squashfs "${symlinks[@]}" -m "/src/manifests/$tool.scm" | tail -n 1)
    export_store_file "$squashfs" "$tool-$version.squashfs"
  fi

  if [[ " $formats " == *" docker "* ]]; then
    tarball=$(guix pack -L /src/packages -f docker "${symlinks[@]}" -m "/src/manifests/$tool.scm" | tail -n 1)
    export_store_file "$tarball" "$tool-$version.docker.tar.gz"

    loaded=$(docker load -i "$out/$tool-$version.docker.tar.gz" | awk '/Loaded image/ { print $NF }')
    docker tag "$loaded" "$prefix/$tool:$version"
    if [[ $loaded != "$prefix/$tool:$version" ]]; then
      docker rmi "$loaded" >/dev/null 2>&1 || true
    fi
    rm -f "$out/$tool-$version.docker.tar.gz"
  fi

  echo "$version" > "$out/$tool.version"
done

{
  echo "process {"
  for f in "$out"/*.version; do
    tool=$(basename "$f" .version)
    version=$(<"$f")
    selector=${tool^^}
    printf "    withName: '.*%s.*' { container = '%s/%s:%s' }\n" "${selector//-/_}" "$prefix" "$tool" "$version"
  done
  echo "}"
} > "$docker_cfg"

echo "[info] wrote $docker_cfg"

{
  echo "process {"
  for f in "$out"/*.version; do
    tool=$(basename "$f" .version)
    version=$(<"$f")
    selector=${tool^^}
    printf "    withName: '.*%s.*' { container = \"\${projectDir}/containers/out/%s-%s.squashfs\" }\n" "${selector//-/_}" "$tool" "$version"
  done
  echo "}"
} > "$singularity_cfg"

echo "[info] wrote $singularity_cfg"
