process SAMTOOLS_INDEX {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam)

    output:
    tuple val(meta), path(bam), path("*.bai"), emit: bam_bai
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    """
    samtools index -@ ${task.cpus} ${args} ${bam}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    """
    touch ${bam}.bai

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_FLAGSTAT {
    tag "${meta.id}"
    label 'process_mono'

    input:
    tuple val(meta), path(bam), path(bai)

    output:
    tuple val(meta), path("*.flagstat"), emit: flagstat
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    samtools flagstat -@ ${task.cpus} ${bam} > ${prefix}.flagstat

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.flagstat

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_FAIDX {
    tag "${meta.id}"
    label 'process_mono'

    input:
    tuple val(meta), path(fasta)

    output:
    tuple val(meta), path("*.fai"), emit: fai
    tuple val(meta), path("*.sizes"), emit: sizes
    tuple val(meta), path("*.gsize"), emit: gsize
    path "versions.yml", emit: versions

    script:
    """
    samtools faidx ${fasta}
    cut -f 1,2 ${fasta}.fai > ${meta.id}.sizes
    grep -v '^>' ${fasta} | tr -cd 'ACGTacgt' | wc -c > ${meta.id}.gsize

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    """
    touch ${fasta}.fai ${meta.id}.sizes
    echo 1000000 > ${meta.id}.gsize

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_FILTER {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam)

    output:
    tuple val(meta), path("*.filtered.bam"), path("*.filtered.bam.bai"), emit: bam_bai
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    def exclude = task.ext.exclude ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    samtools index -@ ${task.cpus} ${bam}
    samtools idxstats ${bam} \\
        | awk -v ex='${exclude}' 'BEGIN { OFS = "\\t"; n = split(ex, a, ","); for (i = 1; i <= n; i++) drop[a[i]] = 1 } \$1 != "*" && !(\$1 in drop) { print \$1, 0, \$2 }' \\
        > keep.bed
    samtools view -@ ${task.cpus} -b -h ${args} -L keep.bed -o ${prefix}.filtered.bam ${bam}
    samtools index -@ ${task.cpus} ${prefix}.filtered.bam

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.filtered.bam ${prefix}.filtered.bam.bai

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_MARKDUP {
    tag "${meta.id}"
    label 'process_quad'

    input:
    tuple val(meta), path(bam), path(bai)

    output:
    tuple val(meta), path("*.markdup.bam"), path("*.markdup.bam.bai"), emit: marked
    tuple val(meta), path("*.dedup.bam"), path("*.dedup.bam.bai"), emit: dedup
    tuple val(meta), path("*.markdup.stats.txt"), emit: stats
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    samtools collate -@ ${task.cpus} -O -u ${bam} ${prefix}.collate \\
        | samtools fixmate -@ ${task.cpus} -m -u - - \\
        | samtools sort -@ ${task.cpus} -m 1G -T ${prefix}.sort -u - \\
        | samtools markdup -@ ${task.cpus} ${args} -s -f ${prefix}.markdup.stats.txt - ${prefix}.markdup.bam
    samtools index -@ ${task.cpus} ${prefix}.markdup.bam
    samtools view -@ ${task.cpus} -b -F 1024 -o ${prefix}.dedup.bam ${prefix}.markdup.bam
    samtools index -@ ${task.cpus} ${prefix}.dedup.bam

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.markdup.bam ${prefix}.markdup.bam.bai ${prefix}.dedup.bam ${prefix}.dedup.bam.bai ${prefix}.markdup.stats.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_FRAGFILTER {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam), path(bai)

    output:
    tuple val(meta), path("*.frag${meta.max_fragment}.bam"), path("*.frag${meta.max_fragment}.bam.bai"), emit: bam_bai
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    samtools view -@ ${task.cpus} -b -h -e 'tlen < ${meta.max_fragment} && tlen > -${meta.max_fragment}' -o ${prefix}.frag${meta.max_fragment}.bam ${bam}
    samtools index -@ ${task.cpus} ${prefix}.frag${meta.max_fragment}.bam

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.frag${meta.max_fragment}.bam ${prefix}.frag${meta.max_fragment}.bam.bai

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}

process SAMTOOLS_STATS {
    tag "${meta.id}"
    label 'process_dual'

    input:
    tuple val(meta), path(bam), path(bai)

    output:
    tuple val(meta), path("*.stats"), path("*.flagstat"), path("*.idxstats"), emit: stats
    path "versions.yml", emit: versions

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    samtools stats -@ ${task.cpus} ${bam} > ${prefix}.stats
    samtools flagstat -@ ${task.cpus} ${bam} > ${prefix}.flagstat
    samtools idxstats ${bam} > ${prefix}.idxstats

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.stats ${prefix}.flagstat ${prefix}.idxstats

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        samtools: stub
    END_VERSIONS
    """
}
