from pydantic import BaseModel, EmailStr, Field
from uuid import UUID
from datetime import datetime
from typing import Optional


class SignupRequest(BaseModel):
    company_name: str = Field(..., min_length=2, max_length=255)
    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)
    full_name: str = Field(..., min_length=2, max_length=255)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class UserInfo(BaseModel):
    id: UUID
    email: str
    full_name: str
    role: str
    company_id: UUID

    class Config:
        from_attributes = True


class CompanyInfo(BaseModel):
    id: UUID
    name: str
    slug: str
    plan: str

    class Config:
        from_attributes = True


class AuthResponse(BaseModel):
    user: UserInfo
    company: CompanyInfo
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class MeResponse(BaseModel):
    user: UserInfo
    company: CompanyInfo
