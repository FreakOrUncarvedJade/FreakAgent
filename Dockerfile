# AllFusion application image (public edition): five Python services, one locked dependency set.
# GPU: torch is pinned to +cu124; run with the compose device reservation.
FROM python:3.11-slim

ARG PIP_INDEX_URL=https://pypi.org/simple
ARG TORCH_INDEX_URL=https://download.pytorch.org/whl/cu124

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_INDEX_URL=${PIP_INDEX_URL} \
    HF_ENDPOINT=https://hf-mirror.com

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       libgl1 libglib2.0-0 libgomp1 libmagic1 curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.lock ./
RUN pip install --no-cache-dir --extra-index-url ${TORCH_INDEX_URL} -r requirements.lock

COPY . .

RUN useradd --create-home --uid 10001 af \
    && mkdir -p /app/logs /app/outputs /app/data /app/unified_agent/data /app/query_gateway/logs /app/query_gateway/data \
       /app/kb_service/data /app/qa_harness/data /app/doc_parser/data \
    && chown -R af:af /app/logs /app/outputs /app/data /app/unified_agent/data /app/query_gateway/logs /app/query_gateway/data \
       /app/kb_service/data /app/qa_harness/data /app/doc_parser/data

USER af

EXPOSE 8000 8002 8003 8004 8130

CMD ["python", "-m", "uvicorn", "unified_agent.api.agent:app", "--host", "0.0.0.0", "--port", "8000"]
