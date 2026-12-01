process BOWTIE2_BUILD {
    tag "${meta.id}"
    label 'process_octa'

    input:
    tuple val(meta), path(fasta)

    output:
    tuple val(meta), path("bowtie2"), emit: index
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    """
    mkdir bowtie2
    bowtie2-build --threads ${task.cpus} ${args} ${fasta} bowtie2/${meta.id}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bowtie2: \$( bowtie2 --version 2>&1 | sed -n "1s/.*version //p" )
    END_VERSIONS
    """

    stub:
    """
    mkdir bowtie2
    touch bowtie2/${meta.id}.1.bt2 bowtie2/${meta.id}.rev.1.bt2

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bowtie2: stub
    END_VERSIONS
    """
}

process BOWTIE2_ALIGN {
    tag "${meta.id}"
    label 'process_octa'

    input:
    tuple val(meta), path(reads), path(index)

    output:
    tuple val(meta), path("*.bam"), emit: bam
    tuple val(meta), path("*.bowtie2.log"), emit: log
    path "versions.yml", emit: versions

    script:
    def args = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    def input = meta.single_end ? "-U ${reads}" : "-1 ${reads[0]} -2 ${reads[1]}"
    def sort_threads = Math.max(1, (task.cpus as int).intdiv(4))
    """
    idx=\$(find -L ${index}/ -name '*.rev.1.bt2' -o -name '*.rev.1.bt2l' | head -n 1 | sed -E 's/\\.rev\\.1\\.bt2l?\$//')
    if [[ -z \$idx ]]; then
        echo "no bowtie2 index found in ${index}" >&2
        exit 1
    fi

    bowtie2 \\
        -p ${task.cpus} \\
        ${args} \\
        -x \$idx \\
        ${input} \\
        2> ${prefix}.bowtie2.log \\
        | samtools sort -@ ${sort_threads} -m 1G -T ${prefix}.tmp -o ${prefix}.bam -

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bowtie2: \$( bowtie2 --version 2>&1 | sed -n "1s/.*version //p" )
        samtools: \$( samtools --version | sed -n "1s/samtools //p" )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.bam ${prefix}.bowtie2.log

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        bowtie2: stub
    END_VERSIONS
    """
}
