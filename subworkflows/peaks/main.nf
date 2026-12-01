include { MACS3_CALLPEAK  } from '../../modules/macs3/main'
include { SEACR_CALLPEAK  } from '../../modules/seacr/main'
include { BEDTOOLS_PEAKQC } from '../../modules/bedtools/main'

workflow PEAKS {
    take:
    bam_bai
    gsize
    sizes
    blacklist
    callers

    main:
    controls = bam_bai.map { meta, bam, _bai -> [meta.id, bam] }
    paired = bam_bai.branch { meta, _bam, _bai ->
        with_control: meta.control
        alone: true
    }
    targets = paired.with_control
        .map { meta, bam, _bai -> [meta.control, meta, bam] }
        .combine(controls, by: 0)
        .map { _ctrl, meta, bam, ctrl -> [meta, bam, ctrl] }
        .mix(paired.alone.map { meta, bam, _bai -> [meta, bam, []] })

    macs_callers = callers.findAll { c -> c.startsWith('macs3_') }
    MACS3_CALLPEAK(
        targets
            .combine(channel.fromList(macs_callers))
            .map { meta, bam, ctrl, peak -> [meta.genome, meta + [peak: peak], bam, ctrl] }
            .combine(gsize, by: 0)
            .map { _g, meta, bam, ctrl, gs -> [meta, bam, ctrl, gs] }
    )
    peaks = MACS3_CALLPEAK.out.peaks
    versions = MACS3_CALLPEAK.out.versions

    if ('seacr' in callers) {
        SEACR_CALLPEAK(
            targets
                .map { meta, bam, ctrl -> [meta.genome, meta + [peak: 'seacr'], bam, ctrl] }
                .combine(sizes, by: 0)
                .map { _g, meta, bam, ctrl, s -> [meta, bam, ctrl, s] }
        )
        peaks = peaks.mix(SEACR_CALLPEAK.out.peaks)
        versions = versions.mix(SEACR_CALLPEAK.out.versions)
    }

    BEDTOOLS_PEAKQC(
        peaks
            .map { meta, p -> [meta.id, meta, p] }
            .combine(bam_bai.map { meta, bam, _bai -> [meta.id, bam] }, by: 0)
            .map { _id, meta, p, bam -> [meta.genome, meta, p, bam] }
            .combine(blacklist, by: 0)
            .map { _g, meta, p, bam, bl -> [meta, p, bam, bl] }
    )

    frip = BEDTOOLS_PEAKQC.out.frip
        .map { _meta, f -> f.text }
        .collectFile(
            name: 'frip_mqc.tsv',
            storeDir: "${params.outdir}/multiqc_custom",
            sort: true,
            seed: "# id: 'frip'\n# section_name: 'Peaks and FRiP'\n# plot_type: 'table'\nSample\tsample\tcaller\tpeaks\treads\treads_in_peaks\tfrip\n",
        )

    emit:
    peaks         = BEDTOOLS_PEAKQC.out.peaks
    multiqc_files = frip.mix(MACS3_CALLPEAK.out.xls.map { _meta, x -> x })
    versions      = versions.mix(BEDTOOLS_PEAKQC.out.versions)
}
