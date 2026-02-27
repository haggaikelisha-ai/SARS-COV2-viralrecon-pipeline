# Original Course Instructions vs What Actually Worked

**Author:** Haggai Elisha Kipuyo | MSc Bioinformatics Scholar
**Course:** FutureLearn Bioinformatics Training

---

## Introduction

I followed the FutureLearn course instructions for nf-core/viralrecon step by step. The instructions are well written but assume you are running on a server or HPC with plenty of RAM, fast internet, and a clean environment. On my personal 16 GB laptop things did not work the same way. This document shows exactly what the course said, what I ran, what happened, and what I changed — so you can understand not just the fix but the reason behind it.

---

## Installation: Conda vs Docker

### What the course said

```bash
conda config --add channels defaults
conda config --add channels bioconda
conda config --add channels conda-forge
conda create --name nextflow nextflow
conda activate nextflow
```

Then run the pipeline with `-profile conda`.

### What I did instead

I installed Docker and used `-profile docker`.

```bash
sudo apt update
sudo apt install docker.io
sudo systemctl start docker
sudo systemctl enable docker
sudo usermod -aG docker $USER
```

### Why I switched

The conda profile tells Nextflow to build a separate conda environment for every tool in the pipeline at runtime. On my machine this was slow and kept failing partway through. Docker packages each tool in a pre-built container image that is pulled once and reused. It is faster, more reliable, and what nf-core themselves recommend for local use. If you have Docker installed, use `-profile docker` rather than `-profile conda`.

---

## The Run Command: Side by Side

### What the course said

```bash
nextflow run nf-core/viralrecon -profile conda \
  --max_memory '12.GB' --max_cpus 4 \
  --input samplesheet.csv \
  --outdir results/viralrecon \
  --protocol amplicon \
  --genome 'MN908947.3' \
  --primer_set artic \
  --primer_set_version 3 \
  --skip_kraken2 \
  --skip_assembly \
  --skip_pangolin \
  --skip_nextclade \
  --skip_asciigenome \
  --platform illumina \
  -resume
```

### What actually worked on my machine

```bash
nextflow run nf-core/viralrecon \
  -profile docker \
  -c custom.config \
  --input input/samplesheet.csv \
  --outdir results/viralrecon \
  --protocol amplicon \
  --platform illumina \
  --fasta /home/haggai/Desktop/analysis/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.fna \
  --gff /home/haggai/Desktop/analysis/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.gff \
  --primer_bed /home/haggai/Desktop/analysis/input/references/nCoV-2019.primer.bed \
  --primer_set_version 3 \
  --skip_kraken2 \
  --skip_assembly \
  --skip_pangolin \
  --skip_nextclade \
  -resume
```

---

## Parameter Changes Explained

| Parameter | Course Command | My Working Command | Why It Changed |
|-----------|---------------|-------------------|----------------|
| `-profile` | `conda` | `docker` | Conda profile unstable on laptop; Docker more reliable |
| `-c` | Not used | `-c custom.config` | Needed to cap memory and fix container images |
| `--max_memory` | `'12.GB'` in command | Moved to `custom.config` | Command-line flag not sufficient to override process labels |
| `--max_cpus` | `4` in command | Moved to `custom.config` | Cleaner to manage everything in one place |
| `--genome` | `'MN908947.3'` | Removed | Triggers GitHub download at runtime; replaced with local file |
| `--primer_set` | `artic` | Removed | Triggers GitHub download at runtime; replaced with local file |
| `--fasta` | Not used | Local absolute path | Replaced `--genome`; no runtime download needed |
| `--gff` | Not used | Local absolute path | Required when not using `--genome` |
| `--primer_bed` | Not used | Local absolute path | Replaced `--primer_set`; no runtime download needed |
| `--skip_asciigenome` | Used | Removed | No longer needed once other issues were resolved |
| `--skip_kraken2` | Used | Kept | Skipping Kraken2 as in course instructions |

---

## The Errors I Hit and What Fixed Them

### Error 1 — Memory crash on FastQC

The pipeline requested 36 GB RAM for FastQC. My laptop has 16 GB. `--max_memory '12.GB'` in the command was not enough on its own.

**Fix:** Add a `custom.config` that overrides memory at the process label level with `resourceLimits` and `withLabel` blocks.

### Error 2 — Docker exit status 125 on Mosdepth and iVar

The pipeline tried to pull container images from Seqera Wave, an online container service. Docker could not reach it and failed with exit code 125.

**Fix:** Add `wave { enabled = false }` to `custom.config` and specify alternative Biocontainers images for the two affected processes.

### Error 3 — Kraken2 S3 validation at startup

Even with `--skip_kraken2`, the pipeline validated the default `--kraken2_db` S3 path at startup and failed because it could not reach Amazon S3.

**Fix:** Add `--kraken2_db false` to the run command to override the default.

### Error 4 — Conversion error from duplicate config files

I tried creating a separate `nextflow.config` to disable Wave, which conflicted with `custom.config` and caused a `Conversion = '4'` error.

**Fix:** Delete `nextflow.config` and put everything in one `custom.config` file.

### Error 5 — GitHub reference files failed to download

`--genome 'MN908947.3'` and `--primer_set artic` trigger downloads from GitHub at runtime. These downloads failed intermittently.

**Fix:** Download the reference files once, save them locally, and use `--fasta`, `--gff`, and `--primer_bed` with absolute local paths.

---

## The Complete custom.config

This single file resolved all the issues above:

```groovy
process {
    resourceLimits = [
        memory: 15.GB,
        cpus: 4
    ]
    withLabel: process_low {
        memory = 6.GB
        cpus   = 2
    }
    withLabel: process_medium {
        memory = 12.GB
        cpus   = 4
    }
    withLabel: process_high {
        memory = 12.GB
        cpus   = 4
    }
    withName: 'MOSDEPTH_GENOME|MOSDEPTH_AMPLICON' {
        container = 'quay.io/biocontainers/mosdepth:0.3.3--hdfd78af_1'
    }
    withName: 'NFCORE_VIRALRECON:VIRALRECON:VARIANTS_IVAR:IVAR_VARIANTS_TO_VCF' {
        container = 'quay.io/biocontainers/python:3.9--1'
    }
    withName: 'NFCORE_VIRALRECON:VIRALRECON:BAM_VARIANT_DEMIX_BOOT_FREYJA:FREYJA_BOOT' {
        ext.args = '--nb 10 --nt 1'
        memory = 12.GB
        cpus   = 1
    }
}

wave {
    enabled = false
}
```

---

## Final Results

After all fixes, all 5 samples completed successfully:

| Sample | Input Reads | % Mapped | Median Coverage | SNPs | INDELs | Missense Variants |
|--------|-------------|----------|-----------------|------|--------|-------------------|
| ERR5181310 | 1,825,254 | 100.0% | 5790x | 26 | 6 | 14 |
| ERR5405022 | 309,132 | 100.0% | 603x | 30 | 4 | 22 |
| ERR5556343 | 433,660 | 99.94% | 1078x | 32 | 2 | 21 |
| ERR5743893 | 396,664 | 94.59% | 718x | 27 | 1 | 21 |
| SRR13500958 | 147,798 | 97.27% | 749x | 20 | 0 | 10 |

---

## Key Takeaways for Students

**1. The course instructions work on a server. On a laptop you need a custom config.** The memory and CPU defaults are designed for HPC. Always create a `custom.config` that matches what your machine actually has.

**2. Docker is more reliable than Conda for nf-core pipelines.** If you have Docker installed, use `-profile docker`. It is faster and avoids dependency conflicts.

**3. Exit status 125 means Docker could not pull a container.** It is not a tool error. Check the `Command error:` section for the Docker message.

**4. Download your reference files once and store them locally.** Do not rely on `--genome` and `--primer_set` to download files at runtime. One bad network moment breaks the whole run.

**5. Use `-resume` every single time you restart.** Without it you lose all your cached work and the pipeline starts from zero.

**6. Keep everything in one config file.** Mixing a `nextflow.config` with a `-c custom.config` causes conflicts. One file, one place.
