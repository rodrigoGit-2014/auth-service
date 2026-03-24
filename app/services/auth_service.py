import re
import logging
from datetime import datetime, timedelta, timezone
from uuid import UUID

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.security import (
    hash_password, verify_password, create_access_token,
    create_refresh_token, hash_token, decode_access_token
)
from app.models.company import Company
from app.models.user import User
from app.models.refresh_token import RefreshToken
from app.repositories.company_repository import CompanyRepository
from app.repositories.user_repository import UserRepository
from app.repositories.token_repository import TokenRepository
from app.schemas.auth import SignupRequest, AuthResponse, UserInfo, CompanyInfo, TokenResponse, MeResponse

logger = logging.getLogger(__name__)


def _slugify(text: str) -> str:
    slug = text.lower().strip()
    slug = re.sub(r'[^\w\s-]', '', slug)
    slug = re.sub(r'[\s_]+', '-', slug)
    slug = re.sub(r'-+', '-', slug)
    return slug.strip('-')


class AuthService:
    def __init__(self, db: Session):
        self.db = db
        self.company_repo = CompanyRepository(db)
        self.user_repo = UserRepository(db)
        self.token_repo = TokenRepository(db)

    def signup(self, request: SignupRequest) -> AuthResponse:
        existing_user = self.user_repo.get_by_email(request.email)
        if existing_user:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A user with this email already exists"
            )

        slug = _slugify(request.company_name)
        existing_company = self.company_repo.get_by_slug(slug)
        if existing_company:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A company with this name already exists"
            )

        company = Company(name=request.company_name, slug=slug)
        self.company_repo.create(company)

        user = User(
            company_id=company.id,
            email=request.email,
            password_hash=hash_password(request.password),
            full_name=request.full_name,
            role="owner",
        )
        self.user_repo.create(user)

        access_token = create_access_token(user.id, company.id, user.role)
        raw_refresh = create_refresh_token()
        refresh_token_record = RefreshToken(
            user_id=user.id,
            token_hash=hash_token(raw_refresh),
            expires_at=datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
        self.token_repo.create(refresh_token_record)

        self.db.commit()

        logger.info(f"New company registered: {company.name} ({company.slug})")

        return AuthResponse(
            user=UserInfo.model_validate(user),
            company=CompanyInfo.model_validate(company),
            access_token=access_token,
            refresh_token=raw_refresh,
        )

    def login(self, email: str, password: str) -> AuthResponse:
        user = self.user_repo.get_by_email(email)
        if not user or not verify_password(password, user.password_hash):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password"
            )

        if not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="User account is disabled"
            )

        if not user.company.is_active:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Company account is disabled"
            )

        self.user_repo.update_last_login(user)

        access_token = create_access_token(user.id, user.company_id, user.role)
        raw_refresh = create_refresh_token()
        refresh_token_record = RefreshToken(
            user_id=user.id,
            token_hash=hash_token(raw_refresh),
            expires_at=datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
        self.token_repo.create(refresh_token_record)

        self.db.commit()

        return AuthResponse(
            user=UserInfo.model_validate(user),
            company=CompanyInfo.model_validate(user.company),
            access_token=access_token,
            refresh_token=raw_refresh,
        )

    def refresh(self, raw_refresh_token: str) -> TokenResponse:
        token_hash = hash_token(raw_refresh_token)
        stored_token = self.token_repo.get_by_hash(token_hash)

        if not stored_token:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid refresh token"
            )

        if stored_token.expires_at < datetime.now(timezone.utc):
            self.token_repo.revoke(stored_token)
            self.db.commit()
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Refresh token has expired"
            )

        user = self.user_repo.get_by_id(stored_token.user_id)
        if not user or not user.is_active:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="User not found or disabled"
            )

        # Rotate refresh token
        self.token_repo.revoke(stored_token)

        new_access = create_access_token(user.id, user.company_id, user.role)
        new_raw_refresh = create_refresh_token()
        new_refresh_record = RefreshToken(
            user_id=user.id,
            token_hash=hash_token(new_raw_refresh),
            expires_at=datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
        self.token_repo.create(new_refresh_record)

        self.db.commit()

        return TokenResponse(access_token=new_access, refresh_token=new_raw_refresh)

    def logout(self, raw_refresh_token: str) -> None:
        token_hash = hash_token(raw_refresh_token)
        stored_token = self.token_repo.get_by_hash(token_hash)
        if stored_token:
            self.token_repo.revoke(stored_token)
            self.db.commit()

    def get_me(self, user_id: UUID) -> MeResponse:
        user = self.user_repo.get_by_id(user_id)
        if not user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User not found"
            )
        return MeResponse(
            user=UserInfo.model_validate(user),
            company=CompanyInfo.model_validate(user.company),
        )
