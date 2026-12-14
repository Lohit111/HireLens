import uuid

from sqlalchemy import String
from sqlalchemy.orm import Mapped, mapped_column

from models.database import Base


class ExternalJob(Base):
    __tablename__ = "external_jobs"

    id: Mapped[uuid.UUID] = mapped_column(primary_key=True, default=uuid.uuid4)
    link: Mapped[str] = mapped_column(String, unique=True, nullable=False)
