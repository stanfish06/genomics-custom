include { BOWTIE2_BUILD  } from '../../modules/bowtie2/main'
include { SAMTOOLS_FAIDX } from '../../modules/samtools/main'

workflow PREPARE_GENOME {
    take:
    genomes

    main:
    SAMTOOLS_FAIDX(genomes.map { g -> [[id: g.id, genome: g.id], g.fasta] })

    bt2 = genomes.branch { g ->
        prebuilt: g.bowtie2_index
        build: true
    }
    BOWTIE2_BUILD(bt2.build.map { g -> [[id: g.id, genome: g.id], g.fasta] })
    index = bt2.prebuilt.map { g -> [g.id, g.bowtie2_index] }
        .mix(BOWTIE2_BUILD.out.index.map { meta, dir -> [meta.id, dir] })

    sizes = SAMTOOLS_FAIDX.out.sizes.map { meta, f -> [meta.id, f] }
    gsize = SAMTOOLS_FAIDX.out.gsize
        .map { meta, f -> [meta.id, f.text.trim() as long] }
        .join(genomes.map { g -> [g.id, g.gsize] })
        .map { id, computed, given -> [id, given ?: computed] }
    blacklist = genomes.map { g -> [g.id, g.blacklist ?: []] }

    emit:
    index     = index
    sizes     = sizes
    gsize     = gsize
    blacklist = blacklist
    versions  = SAMTOOLS_FAIDX.out.versions.mix(BOWTIE2_BUILD.out.versions)
}
