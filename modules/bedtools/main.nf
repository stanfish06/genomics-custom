process BEDTOOLS_PEAKQC {
    tag "${meta.id}:${meta.peak}"
    label 'process_mono'

    input:
    tuple val(meta), path(peaks), path(bam), path(blacklist)

    output:
    tuple val(meta), path("*.filtered.bed"), emit: peaks
    tuple val(meta), path("*.frip.tsv"), emit: frip
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}.${meta.peak}"
    def filter = blacklist ? "bedtools intersect -v -a - -b ${blacklist}" : 'cat'
    """
    grep -v '^#' ${peaks} | grep -v '^track' | sort -k1,1 -k2,2n | ${filter} > ${prefix}.filtered.bed

    total=\$(bedtools bamtobed -i ${bam} | wc -l)
    inpeak=\$(cut -f 1-3 ${prefix}.filtered.bed | bedtools intersect -u -bed -a ${bam} -b - | wc -l)
    npeaks=\$(wc -l < ${prefix}.filtered.bed)
    awk -v s='${meta.id}' -v c='${meta.peak}' -v n=\$npeaks -v t=\$total -v i=\$inpeak \\
        'BEGIN { OFS = "\\t"; print s "." c, s, c, n, t, i, (t > 0 ? i / t : 0) }' > ${prefix}.frip.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bedtools: \$( bedtools --version | sed -e "s/bedtools v//g" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}.${meta.peak}"
    """
    touch ${prefix}.filtered.bed
    printf '%s.%s\\t%s\\t%s\\t0\\t0\\t0\\t0\\n' ${meta.id} ${meta.peak} ${meta.id} ${meta.peak} > ${prefix}.frip.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bedtools: stub
    END_VERSIONS
    """
}
