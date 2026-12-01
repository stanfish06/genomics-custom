#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
refs=${REFS_DIR:-$root/data/refs}

ucsc=https://hgdownload.soe.ucsc.edu/goldenPath
blacklist_base=https://raw.githubusercontent.com/Boyle-Lab/Blacklist/master/lists
ecoli_url=https://ftp.ncbi.nlm.nih.gov/genomes/all/GCF/000/005/845/GCF_000005845.2_ASM584v2/GCF_000005845.2_ASM584v2_genomic.fna.gz

smoke_build=hg38
smoke_chrom=chr22

declare -A fasta_url=(
  [hg38]=$ucsc/hg38/bigZips/hg38.fa.gz
  [hg19]=$ucsc/hg19/bigZips/hg19.fa.gz
  [mm10]=$ucsc/mm10/bigZips/mm10.fa.gz
  [mm39]=$ucsc/mm39/bigZips/mm39.fa.gz
)
declare -A blacklist_url=(
  [hg38]=$blacklist_base/hg38-blacklist.v2.bed.gz
  [hg19]=$blacklist_base/hg19-blacklist.v2.bed.gz
  [mm10]=$blacklist_base/mm10-blacklist.v2.bed.gz
)

fetch() {
  local url=$1 dest=$2
  if [[ -s $dest ]]; then
    echo "[skip] $dest"
    return
  fi
  echo "[get] $url"
  curl -fsSL --retry 3 "$url" | gzip -dc > "$dest.part"
  mv "$dest.part" "$dest"
}

primary_only() {
  awk '/^>/ { keep = ($1 !~ /_/) } keep' "$1" > "$1.part"
  mv "$1.part" "$1"
}

ecoli() {
  local dest=$refs/ecoli
  mkdir -p "$dest"
  fetch "$ecoli_url" "$dest/genome.fa"
}

smoke() {
  local dest=$refs/smoke
  mkdir -p "$dest"
  fetch "$ucsc/$smoke_build/chromosomes/$smoke_chrom.fa.gz" "$dest/$smoke_chrom.fa"
  if [[ ! -s $dest/$smoke_chrom.blacklist.bed ]]; then
    echo "[get] ${blacklist_url[$smoke_build]} ($smoke_chrom only)"
    curl -fsSL --retry 3 "${blacklist_url[$smoke_build]}" | gzip -dc | awk -v c="$smoke_chrom" '$1 == c' > "$dest/$smoke_chrom.blacklist.bed"
  fi
  ecoli
  ls -l "$dest" "$refs/ecoli"
}

genome() {
  local name=$1
  if [[ -z ${fasta_url[$name]:-} ]]; then
    echo "unknown genome '$name', expected one of: ${!fasta_url[*]}" >&2
    exit 1
  fi
  local dest=$refs/$name
  mkdir -p "$dest"
  if [[ ! -s $dest/genome.fa ]]; then
    fetch "${fasta_url[$name]}" "$dest/genome.fa"
    primary_only "$dest/genome.fa"
  fi
  if [[ -n ${blacklist_url[$name]:-} ]]; then
    fetch "${blacklist_url[$name]}" "$dest/blacklist.bed"
  fi
  ls -l "$dest"
}

target=${1:-smoke}
shift || true
case $target in
  smoke) smoke ;;
  ecoli) ecoli ;;
  genome)
    if [[ $# -eq 0 ]]; then
      echo "usage: $0 genome ${!fasta_url[*]}" >&2
      exit 1
    fi
    for g in "$@"; do genome "$g"; done
    ;;
  *)
    echo "usage: $0 [smoke | ecoli | genome <${!fasta_url[*]}> ...]" >&2
    exit 1
    ;;
esac
