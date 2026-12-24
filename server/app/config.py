"""Server configuration. Fail-closed logging defaults; no payload values here."""
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    # Backend selection: "fake" in this build; real engines plug in later.
    asr_backend: str = "fake"
    normalizer_backend: str = "fake"
    tts_backend: str = "fake"

    # Fake behaviour knobs so UI states are testable.
    fake_latency_ms: int = 0
    fake_fail_rate: float = 0.0
    fake_fail_after_frames: int = 0

    # Hard memory/privacy caps (30 s * 16000 Hz * 2 bytes = 960000).
    max_utterance_bytes: int = 960_000

    log_level: str = "INFO"

    # Optional token pin: when set, only this device token may open a session
    # (prototype-grade shared secret for the docker check; empty = accept any
    # well-formed 64-hex token).
    device_token: str = "" 
