# Troubleshooting Guide

**Author:** Haggai Elisha Kipuyo | MSc Bioinformatics Scholar
**Course:** FutureLearn Bioinformatics Training

---

## Overview

I followed the FutureLearn course instructions for running nf-core/viralrecon on my 16 GB RAM laptop and hit multiple errors before the pipeline completed. This guide documents each error exactly as it appeared, why it happened, and the specific fix I used. I am sharing this so other students on the same course — especially those running on personal laptops rather than servers — do not have to spend hours figuring out the same things.

---

## Error 1: Process Exceeds Available Memory

**When it happened:** First run, at the FastQC step.

**Error message:**
```
Process requirement exceeds available memory -- req: 36 GB; avail: 15.3 GB
```

**What caused it:** nf-core pipelines are designed for HPC clusters. By default, some processes request up to 36 GB RAM. The `--max_memory '12.GB'` flag in the course instructions sets a ceiling in principle but does not always override the per-process resource labels before Nextflow tries to schedule them.

**Fix:** Create a `custom.config` file that explicitly caps memory at the process label level:

```groovy
process {
    resourceLimits = [memory: 15.GB, cpus: 4]
    withLabel: process_low    { memory = 6.GB;  cpus = 2 }
    withLabel: process_medium { memory = 12.GB; cpus = 4 }
    withLabel: process_high   { memory = 12.GB; cpus = 4 }
}
```

Run with: `nextflow run nf-core/viralrecon -c custom.config ...`

---

## Error 2: Docker Container Could Not Be Pulled (Exit Status 125)

**When it happened:** At the MOSDEPTH_GENOME and IVAR_VARIANTS_TO_VCF steps.

**Error message:**
```
Unable to find image 'community.wave.seqera.io/library/mosdepth_htslib:...' locally
docker: Error response from daemon: failed to resolve reference
Command exit status: 125
```

**What caused it:** Modern versions of nf-core pipelines use a service called Seqera Wave to serve some container images on demand. Some machines and network configurations cannot reach the Wave registry. Docker returns exit status 125 when it cannot pull an image — this is a Docker-level failure, not a tool failure.

**How I identified it:** Exit status 125 always means Docker failed to pull a container. The key line to look for is in the `Command error:` section of the Nextflow output, not the `Command output:` section.

**Fix:** Disable Wave and provide alternative container images from Biocontainers (which are publicly available):

```groovy
wave {
    enabled = false
}

process {
    withName: 'MOSDEPTH_GENOME|MOSDEPTH_AMPLICON' {
        container = 'quay.io/biocontainers/mosdepth:0.3.3--hdfd78af_1'
    }
    withName: 'NFCORE_VIRALRECON:VIRALRECON:VARIANTS_IVAR:IVAR_VARIANTS_TO_VCF' {
        container = 'quay.io/biocontainers/python:3.9--1'
    }
}
```

---

## Error 3: Kraken2 Database Validation Failure

**When it happened:** At pipeline startup, before any process ran.

**Error message:**
```
* --kraken2_db (s3://ngi-igenomes/test-data/viralrecon/kraken2_human.tar.gz):
could not validate file format: UnknownHostException
```

**What caused it:** Even when `--skip_kraken2` is included in the command, the pipeline's parameter validator still checks the default `--kraken2_db` path at startup. The default value points to an Amazon S3 bucket. If the machine cannot reach S3, validation fails and the pipeline exits before running anything.

**Fix:** Override the default value to prevent the validator from checking it:

```bash
--skip_kraken2 --kraken2_db false
```

---

## Error 4: Duplicate Config Blocks Cause Type Error

**When it happened:** After I tried to create a separate `nextflow.config` file to disable Wave.

**Error message:**
```
ERROR ~ Conversion = '4'
```

**What caused it:** I had both a `nextflow.config` file in my working directory AND a `custom.config` passed with `-c`. Both files contained a `process { }` block. When Nextflow merged them, the duplicate `cpus = 4` entries caused a type conversion error.

**Fix:** Delete the extra file and keep everything in one config:

```bash
rm nextflow.config
```

All settings — memory, CPUs, container overrides, Wave — should go in one `custom.config` file passed with `-c`.

---

## Error 5: Reference Files Could Not Be Downloaded at Runtime

**When it happened:** On a later run after fixing the container issues.

**Error message:**
```
ERROR ~ Unknown network host: raw.githubusercontent.com
WARN: Unable to stage foreign file: https://github.com/artic-network/.../nCoV-2019.primer.bed
WARN: Unable to stage foreign file: https://github.com/nf-core/test-datasets/.../fna.gz
```

**What caused it:** The course command uses `--genome 'MN908947.3'` and `--primer_set artic`, which tell Nextflow to download reference files from GitHub at pipeline runtime. This is convenient but means any network issue causes a failure even if the files were already downloaded in a previous run — `-resume` does not cache remotely-fetched reference files.

**Fix:** Download the reference files once and store them locally, then use direct file paths instead of the `--genome` and `--primer_set` shortcuts:

```bash
mkdir -p input/references

wget -O input/references/GCA_009858895.3_ASM985889v3_genomic.200409.fna.gz \
  https://github.com/nf-core/test-datasets/raw/viralrecon/genome/MN908947.3/GCA_009858895.3_ASM985889v3_genomic.200409.fna.gz

wget -O input/references/GCA_009858895.3_ASM985889v3_genomic.200409.gff.gz \
  https://github.com/nf-core/test-datasets/raw/viralrecon/genome/MN908947.3/GCA_009858895.3_ASM985889v3_genomic.200409.gff.gz

wget -O input/references/nCoV-2019.primer.bed \
  https://github.com/artic-network/artic-ncov2019/raw/master/primer_schemes/nCoV-2019/V3/nCoV-2019.primer.bed

gunzip input/references/*.gz
```

Then replace `--genome 'MN908947.3'` and `--primer_set artic` with:

```bash
--fasta /absolute/path/to/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.fna \
--gff /absolute/path/to/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.gff \
--primer_bed /absolute/path/to/input/references/nCoV-2019.primer.bed
```

Use absolute paths — relative paths can fail when Nextflow stages files into work subdirectories.

---

## General Tips I Learned

**Always use `-resume`.** Every time you fix an error and rerun, add `-resume`. Nextflow caches every completed process. Without it you restart from scratch every single time, which wastes hours.

**Exit status 125 is always a Docker pull problem.** It is not a tool error. Look at the `Command error:` block in the output — it will show the Docker message telling you which image it failed to pull and why.

**Keep one config file.** Do not mix a `nextflow.config` in your working directory with a `-c custom.config`. Put everything — memory limits, CPU limits, container overrides, Wave settings — in one file.

**Use absolute paths for reference files.** When you provide local reference files with `--fasta`, `--gff`, and `--primer_bed`, always use the full path starting from `/home/...`. Relative paths can fail depending on where Nextflow creates its working directories.

**The `curl: Could not resolve host: www.nextflow.io` warning is harmless.** It appears at startup when Nextflow checks for updates. It does not affect the pipeline at all.
