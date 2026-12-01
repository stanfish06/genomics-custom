process DEEPTOOLS_BAMCOVERAGE {
    tag "${meta.id}"
    label 'process_quad'

    input:
    tuple val(meta), path(bam), path(bai), val(scale)

    output:
    tuple val(meta), path("*.bw"), emit: bigwig
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    def norm = meta.norm ?: 'cpm'
    def prefix = task.ext.prefix ?: "${meta.id}.${norm}"
    def using = norm == 'spikein' && params.spikein_norm == 'henikoff' ? 'None' : 'CPM'
    """
    bamCoverage \\
        --bam ${bam} \\
        -o ${prefix}.bw \\
        --normalizeUsing ${using} \\
        --scaleFactor ${scale} \\
        --numberOfProcessors ${task.cpus} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deeptools: \$( bamCoverage --version | awk '{ print \$NF }' )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}.${meta.norm ?: 'cpm'}"
    """
    touch ${prefix}.bw

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deeptools: stub
    END_VERSIONS
    """
}

process DEEPTOOLS_FRAGMENTSIZE {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam), path(bai)

    output:
    tuple val(meta), path("*.fragment_lengths.txt"), emit: lengths
    tuple val(meta), path("*.fragment_size.txt"), emit: table
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    bamPEFragmentSize \\
        --bamfiles ${bam} \\
        --samplesLabel ${prefix} \\
        --numberOfProcessors ${task.cpus} \\
        --table ${prefix}.fragment_size.txt \\
        --outRawFragmentLengths ${prefix}.fragment_lengths.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deeptools: \$( bamPEFragmentSize --version | awk '{ print \$NF }' )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.fragment_lengths.txt ${prefix}.fragment_size.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        deeptools: stub
    END_VERSIONS
    """
}
