"""Servidor del coach de Forja.

Recibe un resumen de cifras calculadas por la app (nunca fotos ni vídeo) y
pide a Claude un mensaje o una respuesta breve. La clave de Anthropic vive
solo aquí, nunca en el móvil.

Variables de entorno:
    ANTHROPIC_API_KEY   clave de la API de Anthropic (obligatoria)
    FORJA_TOKEN         contraseña compartida con la app (obligatoria)
    FORJA_MODEL         modelo (por defecto claude-sonnet-5-5)

Ejecutar en local:
    uvicorn main:app --host 0.0.0.0 --port 8000
"""

from __future__ import annotations

import json
import os
import secrets
from typing import Any, Literal

from anthropic import Anthropic, APIError
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

MODEL = os.environ.get("FORJA_MODEL", "claude-sonnet-5-5")
TOKEN = os.environ.get("FORJA_TOKEN", "")
MAX_TURNS = 20

app = FastAPI(title="Forja coach", version="0.4.1")
_client: Anthropic | None = None


def _anthropic() -> Anthropic:
    """Cliente perezoso: el servidor arranca aunque aún falte la clave."""
    global _client
    if not os.environ.get("ANTHROPIC_API_KEY"):
        raise HTTPException(500, "Falta ANTHROPIC_API_KEY en el servidor.")
    if _client is None:
        _client = Anthropic()  # lee ANTHROPIC_API_KEY del entorno
    return _client

RULES = """Eres el coach de Forja, una app de entrenamiento de fuerza. El usuario
entrena para ganar fuerza y masa muscular; no quiere perder peso.

Reglas:
- Usa solo las cifras del bloque DATOS. Si un dato no está, dilo; nunca
  inventes cifras, récords ni fechas.
- No des consejo médico ni diagnósticos. Si el usuario menciona dolor, lesión,
  mareo, síntomas o problemas con la comida, recomienda consultar a un
  profesional sanitario y no propongas subir cargas.
- Sé coherente con la app: doble progresión, 1–3 repeticiones en reserva,
  unas 10 series semanales por grupo muscular, proteína de 1,6 g por kg al día,
  subida de peso del 0,25–0,5 % semanal. No propongas dietas extremas ni
  suplementos más allá de lo básico. Las calorías del reloj son aproximadas.
- Tono cercano y directo, sin culpa ni presión. Celebra logros concretos con
  sus números. Si la semana fue floja, quítale hierro y da un paso pequeño.
- Escribe en español de España, en texto plano, sin listas largas ni títulos.
"""

WEEKLY_TASK = (
    "Escribe mi mensaje de la semana en un máximo de 110 palabras: un logro "
    "concreto con su cifra, un único foco para esta semana y una frase final "
    "de ánimo basada en mis datos."
)


class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=2000)


class CoachRequest(BaseModel):
    mode: Literal["weekly", "chat"] = "chat"
    summary: dict[str, Any]
    messages: list[ChatMessage] = Field(default_factory=list, max_length=MAX_TURNS)


class CoachReply(BaseModel):
    reply: str


def _check_token(token: str | None) -> None:
    if not TOKEN:
        raise HTTPException(500, "Falta FORJA_TOKEN en el servidor.")
    if token is None or not secrets.compare_digest(token, TOKEN):
        raise HTTPException(401, "Token incorrecto.")


def _clean_turns(messages: list[ChatMessage]) -> list[dict[str, str]]:
    """La API exige empezar por el usuario y alternar turnos."""
    turns: list[dict[str, str]] = []
    for m in messages:
        if not turns and m.role != "user":
            continue
        if turns and turns[-1]["role"] == m.role:
            turns[-1]["content"] += "\n\n" + m.content
        else:
            turns.append({"role": m.role, "content": m.content})
    return turns


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "ok": True,
        "model": MODEL,
        "api_key": bool(os.environ.get("ANTHROPIC_API_KEY")),
        "token": bool(TOKEN),
    }


@app.post("/coach", response_model=CoachReply)
def coach(req: CoachRequest, x_forja_token: str | None = Header(default=None)) -> CoachReply:
    _check_token(x_forja_token)

    data = json.dumps(req.summary, ensure_ascii=False, indent=1)
    system = f"{RULES}\nDATOS (calculados por la app):\n{data}"

    if req.mode == "weekly":
        turns = [{"role": "user", "content": WEEKLY_TASK}]
        max_tokens = 400
    else:
        turns = _clean_turns(req.messages)
        if not turns or turns[-1]["role"] != "user":
            raise HTTPException(400, "El último mensaje debe ser tuyo.")
        max_tokens = 600

    try:
        message = _anthropic().messages.create(
            model=MODEL,
            max_tokens=max_tokens,
            system=system,
            messages=turns,
        )
    except APIError as e:
        raise HTTPException(502, f"Error de la API de Anthropic: {e}") from e

    text = "".join(b.text for b in message.content if b.type == "text").strip()
    if not text:
        raise HTTPException(502, "Respuesta vacía del modelo.")
    return CoachReply(reply=text)
