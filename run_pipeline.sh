#!/bin/bash
# run_pipeline.sh
# Author: Haggai Elisha Kipuyo | MSc Bioinformatics Scholar
# Course: FutureLearn Bioinformatics Training
#
# Working command for nf-core/viralrecon on a 16 GB RAM laptop
# Update ANALYSIS_DIR below to match your system before running

ANALYSIS_DIR="/home/haggai/Desktop/analysis"
REFERENCES="${ANALYSIS_DIR}/input/references"

conda activate nextflow

nextflow run nf-core/viralrecon \
  -profile docker \
  -c "${ANALYSIS_DIR}/custom.config" \
  --input "${ANALYSIS_DIR}/input/samplesheet.csv" \
  --outdir "${ANALYSIS_DIR}/results/viralrecon" \
  --protocol amplicon \
  --platform illumina \
  --fasta "${REFERENCES}/GCA_009858895.3_ASM985889v3_genomic.200409.fna" \
  --gff "${REFERENCES}/GCA_009858895.3_ASM985889v3_genomic.200409.gff" \
  --primer_bed "${REFERENCES}/nCoV-2019.primer.bed" \
  --primer_set_version 3 \
  --skip_kraken2 \
  --skip_assembly \
  --skip_pangolin \
  --skip_nextclade \
  -resume
