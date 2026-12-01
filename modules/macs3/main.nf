process MACS3_CALLPEAK {
    tag "${meta.id}:${meta.peak}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam), path(control), val(gsize)

    output:
    tuple val(meta), path("*_peaks.{narrowPeak,broadPeak}"), emit: peaks
    tuple val(meta), path("*_peaks.xls"), emit: xls
    tuple val(meta), path("*_summits.bed"), emit: summits, optional: true
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}.${meta.peak}"
    def format = meta.single_end ? 'BAM' : 'BAMPE'
    def ctrl = control ? "-c ${control}" : ''
    """
    macs3 callpeak \\
        -t ${bam} \\
        ${ctrl} \\
        -f ${format} \\
        -g ${gsize} \\
        -n ${prefix} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        macs3: \$( macs3 --version | awk '{ print \$NF }' )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}.${meta.peak}"
    def ext = meta.peak == 'macs3_broad' ? 'broadPeak' : 'narrowPeak'
    """
    touch ${prefix}_peaks.${ext} ${prefix}_peaks.xls

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        macs3: stub
    END_VERSIONS
    """
}
