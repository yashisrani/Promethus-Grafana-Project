# ── Build stage ───────────────────────────────────────────────────────────────
# Using python:3.11-slim to keep the image small (~150 MB)
FROM python:3.11-slim

# Set working directory
WORKDIR /app

# Install Python dependencies first (layer-cached unless requirements.txt changes)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application source
COPY app.py .

# Expose the application port
EXPOSE 8089

# Ensure Python output is sent straight to stdout (critical for kubectl logs)
# and suppress .pyc bytecode writes (avoids silent write errors when running as non-root)
ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1

# Run as a non-root user for security
RUN useradd -m appuser
USER appuser

# Start the Flask application
CMD ["python", "app.py"]
