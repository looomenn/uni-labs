# Lab03

[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/looomenn/uni-labs/blob/089f7e122f5c9468618128e08fbfa3068a2682c2/masters/sem01/iad/lab03/main.ipynb)

**Course:** Intelligent Data Analysis

MLP classification on UNSW-NB15, image classification on EuroSAT with a custom CNN and pretrained ResNet18, and text classification on HumAID with a bidirectional LSTM using random and GloVe embeddings.

## Materials

- [Notebook](main.ipynb) - implementation and experiment outputs.
- [Report (PDF)](iad-lab03.pdf) - Ukrainian report.
- [Report source (Typst)](iad-lab03.typ)

## Experiments

| Dataset   | Models                                | Comparison                                                        |
| --------- | ------------------------------------- | ----------------------------------------------------------------- |
| UNSW-NB15 | MLP, Random Forest                    | Classification metrics and learning curves                        |
| EuroSAT   | Custom CNN, ResNet18                  | Classification metrics, training time, 5%, 20%, and 100% of train |
| HumAID    | BiLSTM with random / GloVe embeddings | Classification metrics and learning curves                        |

## Results

| Experiment                         | Model                 |         Test F1 |
| ---------------------------------- | --------------------- | --------------: |
| UNSW-NB15 (binary F1)              | MLP / Random Forest   | 0.9568 / 0.9612 |
| UNSW-NB15 (non-matching test rows) | MLP / Random Forest   | 0.9045 / 0.9100 |
| EuroSAT (macro F1)                 | CNN / ResNet18        | 0.8830 / 0.9798 |
| HumAID (macro F1)                  | BiLSTM random / GloVe | 0.9531 / 0.9689 |

The recorded run used Python 3.12.4, PyTorch 2.6.0, TorchVision 0.21.0 and CPU (seed 42). The report includes learning curves, confusion matrices and the effect of training-set size.

## Dependencies

Python 3.12 is recommended. A CUDA-capable GPU is recommended for the CNN and ResNet18 experiments; CPU execution is supported but may be slow.

See [requirements.txt](requirements.txt).

| Package           | Version     |
| ----------------- | ----------- |
| `numpy`           | `>=1.26,<3` |
| `pandas`          | `>=2.2,<3`  |
| `scikit-learn`    | `>=1.5,<2`  |
| `matplotlib`      | `>=3.8,<4`  |
| `kagglehub`       | `>=0.3,<2`  |
| `huggingface-hub` | `>=0.27,<2` |
| `pyarrow`         | `>=15`      |
| `gensim`          | `>=4.4,<5`  |
| `torch`           | `>=2.5,<3`  |
| `torchvision`     | `>=0.20,<1` |
| `jupyterlab`      | `>=4,<5`    |
| `ipykernel`       | `>=6,<8`    |

## Running locally

Run the commands from the assignment directory.

### Conda (recommended)

```bash
conda create -n iad-lab03 python=3.12 pip -y
conda activate iad-lab03
```

For GPU acceleration, first install a compatible PyTorch and TorchVision pair using the [official PyTorch installation selector](https://pytorch.org/get-started/locally/). Select the CUDA build supported by your system. For CPU execution, the requirements can be installed directly (or use the CPU command from the same selector).

```bash
python -m pip install -r requirements.txt
python -m ipykernel install --user --name iad-lab03 --display-name "Python (iad-lab03)"
python -m jupyterlab
```

### Python venv

```bash
python -m venv .venv
```

Activate the environment:

```powershell
# Windows (PowerShell)
.\.venv\Scripts\Activate.ps1
```

```bash
# Linux / macOS
source .venv/bin/activate
```

For GPU execution, install PyTorch and TorchVision as described above, then:

```bash
python -m pip install -r requirements.txt
python -m jupyterlab
```

Open `main.ipynb`, select the corresponding kernel and run all cells. Datasets and pretrained weights are downloaded on the first run. Plots are saved to `fig/`.

To check CUDA availability:

```bash
python -c "import torch; print(torch.__version__); print(torch.cuda.is_available())"
```

### Google Colab

Open the notebook using the badge above and select a GPU runtime. Upload `requirements.txt` to the runtime and run:

```python
%pip install -r requirements.txt
```

Keep Colab's compatible preinstalled PyTorch/TorchVision pair if it meets the requirements. Restart the runtime if package installation requests it, then run the notebook.

## Datasets and pretrained weights

- [UNSW-NB15](https://www.kaggle.com/datasets/dhoogla/unswnb15)
- [EuroSAT](https://github.com/phelber/EuroSAT)
- [HumAID](https://huggingface.co/datasets/QCRI/HumAID-all)
- [ResNet18 weights](https://docs.pytorch.org/vision/stable/models/generated/torchvision.models.resnet18.html)
- [GloVe Twitter (100d)](https://github.com/piskvorky/gensim-data)
