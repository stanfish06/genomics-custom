include { FASTQC } from '../../modules/fastqc/main'
include { FASTP  } from '../../modules/fastp/main'

workflow QC_FASTQ {
    take:
    reads

    main:
    FASTQC(reads)
    FASTP(reads)

    multiqc_files = channel.empty()
        .mix(FASTQC.out.zip.map { _meta, zip -> zip })
        .mix(FASTP.out.json.map { _meta, json -> json })

    versions = channel.empty()
        .mix(FASTQC.out.versions)
        .mix(FASTP.out.versions)

    emit:
    reads         = FASTP.out.reads
    multiqc_files = multiqc_files
    versions      = versions
}
