process SEACR_CALLPEAK {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam), path(control), path(sizes)

    output:
    tuple val(meta), path("*.seacr.*.bed"), emit: peaks
    tuple val(meta), path("*.fragments.bg"), emit: bedgraph
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    def max_frag = task.ext.max_fragment_length ?: 1000
    def threshold = control ? 'control.fragments.bg' : params.seacr_threshold
    def norm = control ? params.seacr_norm : 'non'
    """
    to_bedgraph() {
        local bam=\$1 out=\$2
        if [[ "${meta.single_end}" == "true" ]]; then
            bedtools bamtobed -i \$bam | cut -f 1-3
        else
            samtools sort -n -@ ${task.cpus} -o \$out.byname.bam \$bam
            bedtools bamtobed -bedpe -i \$out.byname.bam 2> /dev/null \\
                | awk -v max=${max_frag} 'BEGIN { OFS = "\\t" } \$1 == \$4 && \$6 - \$2 < max { print \$1, \$2, \$6 }'
            rm -f \$out.byname.bam
        fi | sort -k1,1 -k2,2n -k3,3n | bedtools genomecov -bg -i - -g ${sizes} > \$out
    }

    to_bedgraph ${bam} ${prefix}.fragments.bg
    ${control ? "to_bedgraph ${control} control.fragments.bg" : ''}

    SEACR_1.3.sh ${prefix}.fragments.bg ${threshold} ${norm} ${params.seacr_mode} ${prefix}.seacr
    rm -f control.fragments.bg

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        seacr: 1.3
        bedtools: \$( bedtools --version | sed -e "s/bedtools v//g" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.seacr.${params.seacr_mode}.bed ${prefix}.fragments.bg

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        seacr: stub
    END_VERSIONS
    """
}
