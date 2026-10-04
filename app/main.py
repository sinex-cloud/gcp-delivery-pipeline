import os
import socket

from fastapi import FastAPI

app = FastAPI()

APP_VERSION = os.getenv("APP_VERSION", "dev")


@app.get("/")
def root():
    return {
        "message": "Deployed with GitLab CI/CD and Ansible",
        "served_by": socket.gethostname(),
        "version": APP_VERSION,
    }


@app.get("/health")
def health():
    return {"status": "ok"}
