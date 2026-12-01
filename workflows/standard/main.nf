include { QC_FASTQ               } from '../../subworkflows/qc/main'
include { PREPARE_GENOME         } from '../../subworkflows/prepare_genome/main'
include { PEAKS                  } from '../../subworkflows/peaks/main'
include { CONTAMINATION          } from '../../subworkflows/contamination/main'
include { BOWTIE2_ALIGN          } from '../../modules/bowtie2/main'
include { BOWTIE2_ALIGN as BOWTIE2_SPIKEIN } from '../../modules/bowtie2/main'
include { SAMTOOLS_FILTER        } from '../../modules/samtools/main'
include { SAMTOOLS_MARKDUP       } from '../../modules/samtools/main'
include { SAMTOOLS_FRAGFILTER    } from '../../modules/samtools/main'
include { SAMTOOLS_STATS         } from '../../modules/samtools/main'
include { DEEPTOOLS_BAMCOVERAGE  } from '../../modules/deeptools/main'
include { DEEPTOOLS_FRAGMENTSIZE } from '../../modules/deeptools/main'
include { MULTIQC                } from '../../modules/multiqc/main'

def spikeinScale(meta, logfile) {
    def text = logfile.text
    def total_match = text =~ /(\d+) reads; of these:/
    def total = total_match ? total_match[0][1] as long : 0L
    def pattern = meta.single_end ? /(\d+) \([^)]*\) aligned exactly 1 time/ : /(\d+) \([^)]*\) aligned concordantly exactly 1 time/
    def mapped_match = text =~ pattern
    def mapped = mapped_match ? mapped_match[0][1] as long : 0L
    def henikoff = params.spikein_norm == 'henikoff'
    def constant = (params.spikein_constant ?: (henikoff ? 10000 : 100000)) as double
    def scale = null
    if (mapped > 0) {
        scale = henikoff ? constant / mapped : total / (mapped * constant)
    }
    else {
        log.warn("Sample ${meta.id}: 0 reads on spike-in genome ${meta.spikein}; no spike-in bigwig")
    }
    return [meta, total, mapped, scale]
}

workflow STANDARD {
    take:
    reads
    genomes

    main:
    callers = params.peak_callers ? params.peak_callers.tokenize(',').collect { c -> c.trim() } : []

    QC_FASTQ(reads)
    PREPARE_GENOME(genomes)
    trimmed = QC_FASTQ.out.reads
    index = PREPARE_GENOME.out.index

    BOWTIE2_ALIGN(
        trimmed
            .map { meta, fq -> [meta.genome, meta, fq] }
            .combine(index, by: 0)
            .map { _g, meta, fq, idx -> [meta, fq, idx] }
    )
    SAMTOOLS_FILTER(BOWTIE2_ALIGN.out.bam)
    SAMTOOLS_MARKDUP(SAMTOOLS_FILTER.out.bam_bai)

    deduped = params.dedup ? SAMTOOLS_MARKDUP.out.dedup : SAMTOOLS_MARKDUP.out.marked
    by_fragment = deduped.branch { meta, _bam, _bai ->
        short_only: meta.max_fragment
        all: true
    }
    SAMTOOLS_FRAGFILTER(by_fragment.short_only)
    final_bam = by_fragment.all.mix(SAMTOOLS_FRAGFILTER.out.bam_bai)

    SAMTOOLS_STATS(final_bam)
    DEEPTOOLS_FRAGMENTSIZE(SAMTOOLS_MARKDUP.out.marked.filter { meta, _bam, _bai -> !meta.single_end })

    PEAKS(final_bam, PREPARE_GENOME.out.gsize, PREPARE_GENOME.out.sizes, PREPARE_GENOME.out.blacklist, callers)

    BOWTIE2_SPIKEIN(
        trimmed
            .filter { meta, _fq -> meta.spikein }
            .map { meta, fq -> [meta.spikein, meta, fq] }
            .combine(index, by: 0)
            .map { _g, meta, fq, idx -> [meta, fq, idx] }
    )
    spikein = BOWTIE2_SPIKEIN.out.log.map { meta, logfile -> spikeinScale(meta, logfile) }
    spikein_table = spikein
        .map { meta, total, mapped, scale ->
            def fraction = total ? mapped / (total as double) : 0
            [meta.id, meta.spikein, total, mapped, fraction, scale ?: 'NA'].join('\t') + '\n'
        }
        .collectFile(
            name: 'spikein_mqc.tsv',
            storeDir: "${params.outdir}/multiqc_custom",
            sort: true,
            seed: "# id: 'spikein'\n# section_name: 'Spike-in (${params.spikein_norm})'\n# plot_type: 'table'\nSample\tspikein_genome\ttotal\tspikein_mapped\tspikein_fraction\tscale_factor\n",
        )

    cpm_input = final_bam.map { meta, bam, bai -> [meta + [norm: 'cpm'], bam, bai, 1] }
    spikein_input = final_bam
        .map { meta, bam, bai -> [meta.id, meta, bam, bai] }
        .join(spikein.filter { _meta, _t, _m, scale -> scale != null }.map { meta, _t, _m, scale -> [meta.id, scale] })
        .map { _id, meta, bam, bai, scale -> [meta + [norm: 'spikein'], bam, bai, scale] }
    DEEPTOOLS_BAMCOVERAGE(cpm_input.mix(spikein_input))

    multiqc_files = QC_FASTQ.out.multiqc_files
        .mix(BOWTIE2_ALIGN.out.log.map { _meta, f -> f })
        .mix(BOWTIE2_SPIKEIN.out.log.map { _meta, f -> f })
        .mix(SAMTOOLS_STATS.out.stats.map { _meta, s, fs, idx -> [s, fs, idx] }.flatten())
        .mix(DEEPTOOLS_FRAGMENTSIZE.out.lengths.map { _meta, f -> f })
        .mix(PEAKS.out.multiqc_files)
        .mix(spikein_table)

    versions = QC_FASTQ.out.versions
        .mix(PREPARE_GENOME.out.versions)
        .mix(BOWTIE2_ALIGN.out.versions)
        .mix(SAMTOOLS_FILTER.out.versions)
        .mix(SAMTOOLS_MARKDUP.out.versions)
        .mix(PEAKS.out.versions)
        .mix(DEEPTOOLS_BAMCOVERAGE.out.versions)

    if (params.contaminants) {
        CONTAMINATION(trimmed)
        multiqc_files = multiqc_files.mix(CONTAMINATION.out.multiqc_files)
        versions = versions.mix(CONTAMINATION.out.versions)
    }

    MULTIQC(multiqc_files.collect())

    emit:
    bam_bai  = final_bam
    peaks    = PEAKS.out.peaks
    bigwig   = DEEPTOOLS_BAMCOVERAGE.out.bigwig
    versions = versions
}
