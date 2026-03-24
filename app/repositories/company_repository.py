from typing import Optional
from uuid import UUID
from sqlalchemy.orm import Session

from app.models.company import Company


class CompanyRepository:
    def __init__(self, db: Session):
        self.db = db

    def get_by_id(self, company_id: UUID) -> Optional[Company]:
        return self.db.query(Company).filter(Company.id == company_id).first()

    def get_by_slug(self, slug: str) -> Optional[Company]:
        return self.db.query(Company).filter(Company.slug == slug).first()

    def create(self, company: Company) -> Company:
        self.db.add(company)
        self.db.flush()
        return company
