import os
import socket

from fastapi import FastAPI

app = FastAPI()

APP_VERSION = os.getenv("APP_VERSION", "dev")


@app.get("/")
def root():
    return {
        "message": "Hello from gcp-delivery-pipeline",
        "served_by": socket.gethostname(),
        "version": APP_VERSION,
    }


@app.get("/health")
def health():
    return {"status": "ok"}
