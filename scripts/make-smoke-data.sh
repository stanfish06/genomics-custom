#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
dest=${SMOKE_DIR:-$root/data/smoke}
nas=${NAS_DIR:-/home/stan/Git/rnaseq-custom/nas/NetBackup/Projects/bioinformatics}
cutrun_dir=${CUTRUN_DIR:-$nas/cut-and-run/SMAD1}
pilot_dir=${PILOT_DIR:-$nas/datasets/260909-epi-PGC-pilot-admera/8974-0001-09082026_232658}
n_reads=${SMOKE_READS:-1000000}
genome=${SMOKE_GENOME:-human_chr22}
spikein=${SMOKE_SPIKEIN:-ecoli}

mkdir -p "$dest"

head_reads() {
  local src=$1 out=$2
  if [[ -s $out ]]; then
    echo "[skip] $out" >&2
    return
  fi
  echo "[head] $src -> $out ($n_reads reads)" >&2
  set +o pipefail
  gzip -dc "$src" | head -n $((n_reads * 4)) | gzip -1 > "$out.part"
  set -o pipefail
  local lines
  lines=$(gzip -dc "$out.part" | wc -l)
  if (( lines == 0 || lines % 4 != 0 )); then
    echo "[error] $out.part has $lines lines" >&2
    exit 1
  fi
  mv "$out.part" "$out"
}

add() {
  local sample=$1 r1=$2 r2=$3 assay=$4 control=$5 max_fragment=$6 spike=$7
  head_reads "$r1" "$dest/${sample}_1.fastq.gz"
  head_reads "$r2" "$dest/${sample}_2.fastq.gz"
  echo "$sample,$dest/${sample}_1.fastq.gz,$dest/${sample}_2.fastq.gz,$assay,$genome,$spike,$control,$max_fragment"
}

smad1() {
  local s=$1
  echo "$cutrun_dir/$s/trimmed/${s}_1.paired.fastq.gz" "$cutrun_dir/$s/trimmed/${s}_2.paired.fastq.gz"
}

pilot() {
  local s=$1
  echo "$pilot_dir/${s}_S1_L006_R1_001.fastq.gz" "$pilot_dir/${s}_S1_L006_R2_001.fastq.gz"
}

{
  echo "sample,fastq_1,fastq_2,assay,genome,spikein,control,max_fragment"
  add SMAD1_B100_1 $(smad1 SMAD1-B100-1) cutrun IgG 120 "$spikein"
  add IgG $(smad1 IgG) cutrun "" 120 "$spikein"
  add CT_H3K27ac_ESI $(pilot CT_H3K27ac_ESI_Ad2.5) cuttag "" "" "$spikein"
  add ATAC_ESI $(pilot ATAC_ESI_Ad2.2) atac "" "" none
} > "$dest/samplesheet.csv.part"
mv "$dest/samplesheet.csv.part" "$dest/samplesheet.csv"

cat "$dest/samplesheet.csv"
ls -l "$dest"
