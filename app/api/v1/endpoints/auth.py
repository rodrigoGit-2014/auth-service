from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.api.deps import get_current_user, TokenData
from app.services.auth_service import AuthService
from app.schemas.auth import (
    SignupRequest, LoginRequest, RefreshRequest,
    AuthResponse, TokenResponse, MeResponse
)

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post("/signup", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
def signup(request: SignupRequest, db: Session = Depends(get_db)):
    service = AuthService(db)
    return service.signup(request)


@router.post("/login", response_model=AuthResponse)
def login(request: LoginRequest, db: Session = Depends(get_db)):
    service = AuthService(db)
    return service.login(request.email, request.password)


@router.post("/refresh", response_model=TokenResponse)
def refresh(request: RefreshRequest, db: Session = Depends(get_db)):
    service = AuthService(db)
    return service.refresh(request.refresh_token)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(
    request: RefreshRequest,
    db: Session = Depends(get_db),
    current_user: TokenData = Depends(get_current_user),
):
    service = AuthService(db)
    service.logout(request.refresh_token)


@router.get("/me", response_model=MeResponse)
def me(
    current_user: TokenData = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    service = AuthService(db)
    return service.get_me(current_user.user_id)
