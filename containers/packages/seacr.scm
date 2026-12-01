(define-module (seacr)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system copy)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages statistics))

(define-public seacr
  (package
    (name "seacr")
    (version "1.3")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://github.com/FredHutch/SEACR/archive/refs/tags/v"
                           version ".tar.gz"))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "002l733vy83k2p1rs72s59gbxj60qx6m6ld1p4vpvzgwmjdx8lfs"))))
    (build-system copy-build-system)
    (arguments
     (list
      #:install-plan
      #~'(("SEACR_1.3.sh" "bin/")
          ("SEACR_1.3.R" "bin/"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'make-executable
            (lambda _
              (chmod (string-append #$output "/bin/SEACR_1.3.sh") #o755))))))
    (inputs (list bash-minimal r-minimal))
    (home-page "https://github.com/FredHutch/SEACR")
    (synopsis "Sparse enrichment analysis for CUT&RUN")
    (description
     "SEACR calls enriched regions from sparse CUT&RUN or CUT&Tag bedgraphs using
the global distribution of background signal or an IgG control.")
    (license license:gpl2)))
