(use-modules (seacr))

(concatenate-manifests
  (list (packages->manifest (list seacr))
        (specifications->manifest
          (list "r-minimal" "bedtools" "samtools" "bash" "coreutils" "findutils" "grep" "sed" "gawk" "procps" "gzip"))))
