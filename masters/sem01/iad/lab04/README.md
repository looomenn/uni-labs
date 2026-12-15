# Lab04

[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/looomenn/uni-labs/blob/3864e3d0ca195787c2cc25b128738de75485b9f8/masters/sem01/iad/lab04/main.ipynb)

**Course:** Intelligent Data Analysis

An encoder–decoder Transformer implemented from scratch for English-to-Ukrainian translation, pretrained Hugging Face models for text and image tasks, and visual similarity analysis using photographs of puzzle pieces.

## Experiments

- Transformer from scratch on English–Ukrainian sentence pairs; BLEU and chrF.
- Ukrainian zero-shot classification, summarization and translation using Hugging Face pipelines.
- Full fine-tuning of DistilRoBERTa on HumAID, compared with the TF-IDF baseline from Lab02.
- Text-to-image generation with SD-Turbo.
- DINOv2 embeddings and pairwise Euclidean distances for ten puzzle pieces.

## Materials

- [Notebook](main.ipynb) — implementation and saved results (the primary submission).
- [Report (Typst)](iad-lab04.typ) — experiment details and analysis.
- [Figures](fig/) — plots and generated images.

## Results

| Experiment                         | Result                                             |
| ---------------------------------- | -------------------------------------------------- |
| Transformer (EN -> UK)             | BLEU 37.17; chrF 55.07 (1,000 test pairs)          |
| Ukrainian zero-shot classification | Energy: 0.9993 (one example)                       |
| Ukrainian summarization            | Introduced information absent from the source text |
| DistilRoBERTa (HumAID)             | Macro F1: 0.9766 vs. 0.9650 (Lab02 Linear SVM)     |
| SD-Turbo                           | Three 512 × 512 images, two denoising steps each   |
| DINOv2                             | Closest P01–P02: 0.369; farthest P07–P09: 0.653    |

All experiments were run on CPU with Python 3.12.16, PyTorch 2.15.0 and Transformers 4.57.3. The Transformer completed 15 epochs; DistilRoBERTa fine-tuning took 2,775 s.

## Dependencies

| Package           | Version        |
| ----------------- | -------------- |
| `numpy`           | `>=1.26,<3`    |
| `pandas`          | `>=2.2,<3`     |
| `scikit-learn`    | `>=1.5,<2`     |
| `matplotlib`      | `>=3.8,<4`     |
| `requests`        | `>=2.32,<3`    |
| `Pillow`          | `>=10,<13`     |
| `pyarrow`         | `>=15`         |
| `sacrebleu`       | `>=2.4,<3`     |
| `sentencepiece`   | `>=0.2,<1`     |
| `sacremoses`      | `>=0.1,<1`     |
| `protobuf`        | `>=4.25,<7`    |
| `huggingface-hub` | `>=0.34,<1`    |
| `transformers`    | `==4.57.3`     |
| `accelerate`      | `>=1.1,<2`     |
| `diffusers`       | `>=0.35,<0.37` |
| `torch`           | `>=2.6,<3`     |
| `torchvision`     | `>=0.21,<1`    |
| `jupyterlab`      | `>=4,<5`       |
| `ipykernel`       | `>=6,<8`       |

See [requirements.txt](requirements.txt). These are proposed dependency constraints, not a lockfile. Transformers 4.x is used for the translation and summarization pipelines.

## Running locally

### Conda (recommended)

```bash
conda create -n iad-lab04 python=3.12 pip -y
conda activate iad-lab04
python -m pip install -r requirements.txt
python -m ipykernel install --user --name iad-lab04 --display-name "Python (iad-lab04)"
python -m jupyterlab
```

For an NVIDIA GPU, install a compatible PyTorch/TorchVision CUDA build following the [PyTorch installation guide](https://pytorch.org/get-started/locally/) before installing the other dependencies. Check the selected environment with `python -m pip check`. CPU execution is supported, but training and image generation can be slow.

### Python venv (alternative)

```bash
python -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
# Linux/macOS: source .venv/bin/activate
python -m pip install -r requirements.txt
python -m jupyterlab
```

### Google Colab

Use the badge to open the same notebook. Select a GPU runtime, then clone the repository or upload the lab directory so that `requirements.txt` and `puzzle/` are available. In a setup cell, change to the lab directory (`%cd ...`) and run `%pip install -r requirements.txt`. Restart the runtime if required, then run the notebook. A Colab notebook opened from GitHub does not automatically mount the rest of the repository.

### Puzzle images

Place ten PNG photographs with transparent backgrounds in `puzzle/`, named `1.png` through `10.png`. Each image should contain one piece. The notebook crops the alpha channel bounding box, scales each piece without distortion and places it on a white 224 × 224 canvas. It produces the image grid, distance matrix, CSV and closest/farthest pairs. Add the actual photos before running or sharing the notebook.

### Translation data

Download `ukr-eng.zip` manually from [ManyThings](https://www.manythings.org/anki/) and place it beside `main.ipynb` without extracting it. The final notebook reads `ukr.txt` from the local ZIP because they blocked script access.

### Checkpoints

The Transformer resumes from `transformer_checkpoint.pt` if it exists and saves its state after each completed epoch. DistilRoBERTa checkpoints are stored in `checkpoints/`.The notebook includes the saved experiment outputs, so viewing the results does not require retraining.

The summarization pipeline uses `use_fast=False` to avoid the SentencePiece fast-tokenizer conversion error encountered in the original run.

## Datasets and models

- [ManyThings / Tatoeba translation data](https://www.manythings.org/anki/)
- [HumAID](https://huggingface.co/datasets/QCRI/HumAID-all)
- [mDeBERTa-v3-base-mnli-xnli](https://huggingface.co/MoritzLaurer/mDeBERTa-v3-base-mnli-xnli)
- [mT5 multilingual XL-Sum](https://huggingface.co/csebuetnlp/mT5_multilingual_XLSum)
- [OPUS-MT UK–EN](https://huggingface.co/Helsinki-NLP/opus-mt-uk-en)
- [DistilRoBERTa](https://huggingface.co/distilbert/distilroberta-base)
- [SD-Turbo](https://huggingface.co/stabilityai/sd-turbo)
- [DINOv2-small](https://huggingface.co/facebook/dinov2-small)
