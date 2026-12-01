include { QC_FASTQ      } from './subworkflows/qc/main'
include { CONTAMINATION } from './subworkflows/contamination/main'
include { MULTIQC       } from './modules/multiqc/main'
include { STANDARD      } from './workflows/standard/main'
include { DOWNLOAD      } from './workflows/download/main'

def genomeEntry(name, fasta, bowtie2_index, blacklist, gsize) {
    if (!fasta) {
        error("Genome '${name}' needs a fasta")
    }
    return [
        id: name,
        fasta: file(fasta, checkIfExists: true),
        bowtie2_index: bowtie2_index ? file(bowtie2_index, checkIfExists: true) : null,
        blacklist: blacklist ? file(blacklist, checkIfExists: true) : null,
        gsize: gsize ? gsize as long : null,
    ]
}

workflow {
    main:
    def modes = ['qc', 'standard', 'download']
    if (!(params.mode in modes)) {
        error("Unknown --mode '${params.mode}', expected one of ${modes}")
    }
    if (!params.input) {
        error("--input is required")
    }
    def assays = ['cutrun', 'cuttag', 'atac']
    def norms = ['fraction', 'henikoff']
    if (!(params.spikein_norm in norms)) {
        error("Unknown --spikein_norm '${params.spikein_norm}', expected one of ${norms}")
    }
    def known_callers = ['macs3_narrow', 'macs3_broad', 'seacr']
    def bad_callers = (params.peak_callers ?: '').tokenize(',').collect { c -> c.trim() }.findAll { c -> !(c in known_callers) }
    if (bad_callers) {
        error("Unknown --peak_callers ${bad_callers}, expected any of ${known_callers}")
    }

    if (params.mode == 'download') {
        queries = channel.fromPath(params.input, checkIfExists: true)
            .splitText()
            .map { line -> line.trim() }
            .filter { line -> line && !line.startsWith('#') }
        DOWNLOAD(queries)
    }
    else {
        def rows = file(params.input, checkIfExists: true).splitCsv(header: true).findAll { row -> row.fastq_1 }
        def ids = rows.collect { row -> row.sample }
        def dup_ids = ids.findAll { id -> ids.count(id) > 1 }.unique()
        if (dup_ids) {
            error("Duplicate sample ids in ${params.input}: ${dup_ids}")
        }
        def default_spikein = params.spikein ?: (params.spikein_fasta || params.spikein_bowtie2_index ? 'spikein' : null)

        def samples = rows.collect { row ->
            def single_end = !row.fastq_2
            def assay = row.assay ?: params.assay
            if (!(assay in assays)) {
                error("Sample ${row.sample}: unknown assay '${assay}', expected one of ${assays}")
            }
            if (row.genome && !params.genomes) {
                error("Sample ${row.sample} sets genome '${row.genome}' but --genomes is not given")
            }
            if (params.genomes && !row.genome) {
                error("Sample ${row.sample} has no genome; --genomes needs a genome column in the samplesheet")
            }
            if (row.control && !(row.control in ids)) {
                error("Sample ${row.sample}: control '${row.control}' is not a sample in ${params.input}")
            }
            def spikein = row.spikein ?: default_spikein
            if (spikein == 'none') {
                spikein = null
            }
            def meta = [
                id: row.sample,
                single_end: single_end,
                assay: assay,
                genome: params.genomes ? row.genome : 'genome',
                spikein: spikein,
                control: row.control ?: null,
                max_fragment: row.max_fragment ? row.max_fragment as int : null,
            ]
            def files = single_end
                ? [file(row.fastq_1, checkIfExists: true)]
                : [file(row.fastq_1, checkIfExists: true), file(row.fastq_2, checkIfExists: true)]
            [meta, files]
        }
        reads = channel.fromList(samples)

        if (params.mode == 'qc') {
            QC_FASTQ(reads)
            multiqc_files = QC_FASTQ.out.multiqc_files
            if (params.contaminants) {
                CONTAMINATION(QC_FASTQ.out.reads)
                multiqc_files = multiqc_files.mix(CONTAMINATION.out.multiqc_files)
            }
            MULTIQC(multiqc_files.collect())
        }
        else {
            def used = (samples.collect { s -> s[0].genome } + samples.collect { s -> s[0].spikein }.findAll { g -> g }).unique()
            def entries
            if (params.genomes) {
                entries = file(params.genomes, checkIfExists: true).splitCsv(header: true)
                    .collect { row -> genomeEntry(row.name, row.fasta, row.bowtie2_index, row.blacklist, row.gsize) }
            }
            else {
                entries = [genomeEntry('genome', params.fasta, params.bowtie2_index, params.blacklist, params.gsize)]
                if (params.spikein_fasta) {
                    entries << genomeEntry('spikein', params.spikein_fasta, params.spikein_bowtie2_index, null, null)
                }
            }
            def names = entries.collect { g -> g.id }
            def missing = used.findAll { g -> !(g in names) }
            if (missing) {
                error("Genomes ${missing} are used by samples but not defined (${params.genomes ?: '--fasta/--spikein_fasta'})")
            }
            STANDARD(reads, channel.fromList(entries.findAll { g -> g.id in used }))
        }
    }
}
