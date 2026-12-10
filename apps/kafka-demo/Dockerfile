FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY src/app.py .
# usuario no root (uid fijo para poder usar runAsNonRoot en Kubernetes)
RUN useradd --uid 10001 --no-create-home app
USER 10001
EXPOSE 8000
CMD ["python", "app.py"]
