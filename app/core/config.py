import json
from typing import List
from pydantic_settings import BaseSettings
from pydantic import Field, computed_field


class Settings(BaseSettings):
    DATABASE_URL: str = Field(
        default="postgresql://sales_user:sales_password@localhost:5432/sales_db",
        description="PostgreSQL database URL"
    )

    APP_NAME: str = Field(default="Auth Service", description="Application name")
    APP_VERSION: str = Field(default="1.0.0", description="Application version")
    LOG_LEVEL: str = Field(default="INFO", description="Logging level")
    DEBUG: bool = Field(default=False, description="Debug mode")

    CORS_ORIGINS: str = Field(
        default="http://localhost:3000,http://localhost:8080",
        description="Allowed CORS origins (comma-separated or JSON array)"
    )

    @computed_field
    @property
    def cors_origins_list(self) -> List[str]:
        try:
            parsed = json.loads(self.CORS_ORIGINS)
            if isinstance(parsed, list):
                return parsed
        except (json.JSONDecodeError, TypeError):
            pass
        return [origin.strip() for origin in self.CORS_ORIGINS.split(",") if origin.strip()]

    API_V1_PREFIX: str = Field(default="/api/v1", description="API v1 path prefix")
    PORT: int = Field(default=8001, description="Server port")

    JWT_SECRET: str = Field(
        default="change-me-in-production-use-a-long-random-string",
        description="Secret key for JWT signing"
    )
    JWT_ALGORITHM: str = Field(default="HS256", description="JWT algorithm")
    ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=30, description="Access token TTL in minutes")
    REFRESH_TOKEN_EXPIRE_DAYS: int = Field(default=7, description="Refresh token TTL in days")

    class Config:
        env_file = ".env"
        case_sensitive = False


settings = Settings()
