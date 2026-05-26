FROM pytorch/pytorch:2.2.0-cuda12.1-cudnn8-devel

RUN apt-get update && apt-get install -y --no-install-recommends git && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir megatron-core nltk six regex pybind11

RUN git clone --depth 1 https://github.com/NVIDIA/Megatron-LM.git /workspace/Megatron-LM

RUN python -c "import nltk; nltk.download('punkt', download_dir='/usr/share/nltk_data')"

WORKDIR /workspace/Megatron-LM

COPY scripts/train_entrypoint.sh /workspace/train_entrypoint.sh
COPY scripts/preprocess_entrypoint.sh /workspace/preprocess_entrypoint.sh
RUN chmod +x /workspace/train_entrypoint.sh /workspace/preprocess_entrypoint.sh

ENV PYTHONPATH="/workspace/Megatron-LM"
