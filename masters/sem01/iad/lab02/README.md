# Lab02

[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/github/looomenn/uni-labs/blob/d8b658bfa0edb16e4d7b875c4094faa56e90fbd4/masters/sem01/iad/lab02/main.ipynb)

**Course:** Intelligent Data Analysis

Dimensionality reduction with PCA and t-SNE, K-Means clustering on the UNSW-NB15 dataset, and classification of crisis-related messages from HumAID using TF-IDF and linear models.

## Materials

- [Notebook](main.ipynb) - implementation, plots, and experiment results.
- [Report (PDF)](iad-lab02.pdf)
- [Report (Typst)](iad-lab02.typ)

## Results

| Experiment          | Result                                   |
| ------------------- | ---------------------------------------- |
| PCA + Random Forest | 183 -> 19 features, F1: 0.9616 -> 0.9550 |
| K-Means             | k = 5, Silhouette: 0.3893, ARI: 0.1375   |
| TF-IDF + Linear SVM | Test macro F1: 0.9650                    |

## Dependencies

Python 3.12. The experiments run on CPU; no GPU is required.

All Python dependencies are listed in [requirements.txt](requirements.txt):

| Package           | Version     |
| ----------------- | ----------- |
| `numpy`           | `>=1.26,<3` |
| `pandas`          | `>=2.2,<3`  |
| `scikit-learn`    | `>=1.5,<2`  |
| `matplotlib`      | `>=3.8,<4`  |
| `kagglehub`       | `>=0.3,<2`  |
| `huggingface-hub` | `>=0.27,<2` |
| `pyarrow`         | `>=15`      |
| `wordcloud`       | `>=1.9,<2`  |
| `jupyterlab`      | `>=4,<5`    |
| `ipykernel`       | `>=6,<8`    |

## Running locally

Run the commands from the assignment directory.

### Conda (recommended)

```bash
conda create -n iad-lab02 python=3.12 pip -y
conda activate iad-lab02
python -m pip install -r requirements.txt
python -m ipykernel install --user --name iad-lab02 --display-name "Python (iad-lab02)"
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

```bash
python -m pip install -r requirements.txt
python -m jupyterlab
```

Open `main.ipynb` in JupyterLab or VS Code, select the corresponding Python kernel, and run all cells. The datasets are downloaded on the first run.

### Google Colab

Open the notebook using the badge above. If any dependencies are missing, upload `requirements.txt` to the Colab runtime and run:

```python
%pip install -r requirements.txt
```

## Datasets

- [UNSW-NB15](https://www.kaggle.com/datasets/dhoogla/unswnb15)
- [HumAID](https://huggingface.co/datasets/QCRI/HumAID-all)
