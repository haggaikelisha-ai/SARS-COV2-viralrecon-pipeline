# SARS-CoV-2 Variant Calling Pipeline using nf-core/viralrecon

**Author:** Haggai Elisha Kipuyo | MSc Bioinformatics Scholar

---

## About This Repository

I completed this analysis as part of a FutureLearn Bioinformatics training course. The course provided step-by-step instructions for running nf-core/viralrecon, but those instructions were written for a server or HPC environment. I ran everything on my personal laptop with 16 GB RAM, and the original command did not work straight away.

Rather than giving up, I worked through each error one by one, understood what was causing it, and fixed it. By the end, the pipeline completed successfully for all 5 samples. This repository documents the exact workflow I used — including every customisation I made — so that other students on laptops can follow the same path without losing time to the same errors.

---

## What This Pipeline Does

nf-core/viralrecon is a Nextflow-based pipeline for SARS-CoV-2 whole genome sequencing analysis. In this project I used it to:

- Check and trim raw sequencing reads (FastQC, FastP)
- Align reads to the SARS-CoV-2 reference genome MN908947.3 (Bowtie2)
- Trim ARTIC primers from aligned reads (iVar)
- Call variants — SNPs and INDELs — against the reference (iVar)
- Annotate variants by gene and protein effect (SnpEff)
- Measure genome coverage across all samples (Mosdepth)
- Estimate lineage composition (Freyja)
- Summarise all QC metrics in one interactive report (MultiQC)

---

## Samples Analysed

Five publicly available Illumina SARS-CoV-2 amplicon sequencing datasets:

| Sample | Source |
|--------|--------|
| ERR5181310 | ENA |
| ERR5405022 | ENA |
| ERR5556343 | ENA |
| ERR5743893 | ENA |
| SRR13500958 | NCBI SRA |

Data was downloaded using SRA-toolkit:

```bash
# Create sample list
cat > samples.txt << EOF
ERR5556343
SRR13500958
ERR5743893
ERR5181310
ERR5405022
EOF

# Download all samples
for i in $(cat samples.txt); do fastq-dump --split-files $i; done

# Compress and organise
gzip *.fastq
mkdir data && mv *.fastq.gz data
```

---

## System Requirements

| Requirement | Minimum | My Setup |
|-------------|---------|----------|
| RAM | 12 GB | 16 GB |
| CPUs | 4 | 4 |
| OS | Linux/macOS | Ubuntu |
| Nextflow | >= 23.04 | 25.10.3 |
| Docker | >= 20.10 | Installed via apt |

> **Important note for laptop users:** The course instructions use `-profile conda`. I switched to `-profile docker` because it is more reliable and reproducible on a local machine. If you have Docker installed, I recommend doing the same.

---

## Directory Structure

```
analysis/
├── README.md
├── TROUBLESHOOTING.md
├── ORIGINAL_VS_WORKING_GUIDE.md
├── run_pipeline.sh
├── custom.config
├── input/
│   ├── samplesheet.csv
│   └── references/
│       ├── GCA_009858895.3_ASM985889v3_genomic.200409.fna
│       ├── GCA_009858895.3_ASM985889v3_genomic.200409.gff
│       └── nCoV-2019.primer.bed
├── data/                        # Raw FASTQ files (not tracked in Git)
└── results/
    └── viralrecon/
        ├── multiqc/
        ├── variants/
        ├── fastp/
        └── fastqc/
```

---

## Reference Files

Download reference files before running the pipeline:

```bash
mkdir -p input/references

# Reference genome
wget -O input/references/GCA_009858895.3_ASM985889v3_genomic.200409.fna.gz \
  https://github.com/nf-core/test-datasets/raw/viralrecon/genome/MN908947.3/GCA_009858895.3_ASM985889v3_genomic.200409.fna.gz

# Genome annotation
wget -O input/references/GCA_009858895.3_ASM985889v3_genomic.200409.gff.gz \
  https://github.com/nf-core/test-datasets/raw/viralrecon/genome/MN908947.3/GCA_009858895.3_ASM985889v3_genomic.200409.gff.gz

# ARTIC v3 primer scheme
wget -O input/references/nCoV-2019.primer.bed \
  https://github.com/artic-network/artic-ncov2019/raw/master/primer_schemes/nCoV-2019/V3/nCoV-2019.primer.bed

# Decompress
gunzip input/references/*.gz
```

---

## Samplesheet

Generate the samplesheet automatically using the nf-core helper script:

```bash
wget -L https://raw.githubusercontent.com/nf-core/viralrecon/master/bin/fastq_dir_to_samplesheet.py
python3 fastq_dir_to_samplesheet.py data input/samplesheet.csv -r1 _1.fastq.gz -r2 _2.fastq.gz
```

The resulting file looks like this:

```csv
sample,fastq_1,fastq_2
ERR5181310,data/ERR5181310_1.fastq.gz,data/ERR5181310_2.fastq.gz
ERR5405022,data/ERR5405022_1.fastq.gz,data/ERR5405022_2.fastq.gz
ERR5556343,data/ERR5556343_1.fastq.gz,data/ERR5556343_2.fastq.gz
ERR5743893,data/ERR5743893_1.fastq.gz,data/ERR5743893_2.fastq.gz
SRR13500958,data/SRR13500958_1.fastq.gz,data/SRR13500958_2.fastq.gz
```

---

## Custom Configuration

The course instructions do not include a custom config file, but on a 16 GB laptop you need one. Create `custom.config` in your working directory:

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

**Why this is needed:** The pipeline's default settings request up to 36 GB RAM for a single process. This config caps everything to fit within 16 GB RAM and overrides two container images that the pipeline tries to pull from an online service (Seqera Wave) with equivalent images from Biocontainers.

---

## Running the Pipeline

```bash
conda activate nextflow

nextflow run nf-core/viralrecon \
  -profile docker \
  -c custom.config \
  --input input/samplesheet.csv \
  --outdir results/viralrecon \
  --protocol amplicon \
  --platform illumina \
  --fasta /absolute/path/to/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.fna \
  --gff /absolute/path/to/input/references/GCA_009858895.3_ASM985889v3_genomic.200409.gff \
  --primer_bed /absolute/path/to/input/references/nCoV-2019.primer.bed \
  --primer_set_version 3 \
  --skip_kraken2 \
  --skip_assembly \
  --skip_pangolin \
  --skip_nextclade \
  -resume
```

> Replace `/absolute/path/to/` with your actual full path e.g. `/home/your_username/Desktop/analysis/`

> Always use `-resume` — if the pipeline stops for any reason, this flag lets you continue from where it stopped rather than restarting everything from scratch.

---

## Results

| Sample | Input Reads | Trimmed Reads | % Mapped | Median Coverage | % >10x | SNPs | INDELs | Missense Variants |
|--------|-------------|---------------|----------|-----------------|--------|------|--------|-------------------|
| ERR5181310 | 1,825,254 | 1,466,160 | 100.0% | 5790x | 99% | 26 | 6 | 14 |
| ERR5405022 | 309,132 | 199,038 | 100.0% | 603x | 98% | 30 | 4 | 22 |
| ERR5556343 | 433,660 | 296,626 | 99.94% | 1078x | 98% | 32 | 2 | 21 |
| ERR5743893 | 396,664 | 206,080 | 94.59% | 718x | 98% | 27 | 1 | 21 |
| SRR13500958 | 147,798 | 120,316 | 97.27% | 749x | 100% | 20 | 0 | 10 |

All 5 samples achieved greater than 94% mapping rate and greater than 98% genome coverage at 10x depth, indicating high quality data suitable for variant analysis.

---

## Troubleshooting

See [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for all errors I encountered and how I fixed them.

For a full comparison of the original course command vs what I changed and why, see [ORIGINAL_VS_WORKING_GUIDE.md](ORIGINAL_VS_WORKING_GUIDE.md).

---

## Author

**Haggai Elisha Kipuyo**
MSc Bioinformatics Scholar
FutureLearn Bioinformatics Training

Pipeline: [nf-core/viralrecon](https://nf-co.re/viralrecon) | Reference: MN908947.3 | Primers: ARTIC v3
