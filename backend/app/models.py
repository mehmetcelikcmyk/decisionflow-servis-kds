from typing import Dict, List, Optional, Literal
from pydantic import BaseModel, Field, field_validator


class Coordinate(BaseModel):
    lat: float = Field(..., ge=-90.0, le=90.0)
    lng: float = Field(..., ge=-180.0, le=180.0)

class BlockedPoint(Coordinate):
    reason: str = "Yol engeli"
    type: Literal["road_closed", "heavy_traffic"] = "road_closed"


class Student(BaseModel):
    id: int
    name: str
    stop_name: str
    lat: float
    lng: float
    attending: bool = True


class School(BaseModel):
    name: str
    address: str
    lat: float
    lng: float


class Hospital(BaseModel):
    id: int
    name: str
    district: str
    lat: float
    lng: float
    pediatric_er_score: float = Field(..., ge=0.0, le=10.0)
    trauma_score: float = Field(..., ge=0.0, le=10.0)
    allergy_score: float = Field(..., ge=0.0, le=10.0)
    fever_score: float = Field(..., ge=0.0, le=10.0)
    occupancy_percent: float = Field(..., ge=0.0, le=100.0)


class OptimizeRouteRequest(BaseModel):
    bus_location: Coordinate
    attending_student_ids: List[int]
    blocked_points: List[BlockedPoint] = Field(default_factory=list)
    # Istege bagli. Mobil uygulama kendi okul ve ogrenci listesini gonderirse
    # sunucu veritabani yerine bunlari kullanir, boylece iki taraf ayni rotayi gorur.
    students: Optional[List[Student]] = None
    school: Optional[School] = None


class OptimizeRouteResponse(BaseModel):
    ordered_stop_ids: List[int]
    skipped_student_ids: List[int]
    total_distance_km: float
    total_duration_min: float
    saved_duration_min: float
    saved_fuel_liters: float
    provider: str
    polyline: List[List[float]]
    summary_text: str
    # Durak numarasina gore okula varistan once tahmini gelis suresi (dk) ve mesafe (km).
    stop_eta_minutes: Dict[int, float] = Field(default_factory=dict)
    stop_distance_km: Dict[int, float] = Field(default_factory=dict)


class EmergencyWeights(BaseModel):
    duration: float = Field(0.40, ge=0.0, le=1.0)
    occupancy: float = Field(0.25, ge=0.0, le=1.0)
    pediatric_er: float = Field(0.20, ge=0.0, le=1.0)
    case_match: float = Field(0.15, ge=0.0, le=1.0)


class EmergencyHospitalRequest(BaseModel):
    bus_location: Coordinate
    emergency_type: Literal["bayilma", "travma", "alerji", "yuksek_ates"] = "bayilma"
    weights: Optional[EmergencyWeights] = None


class HospitalRankingItem(BaseModel):
    hospital_id: int
    name: str
    topsis_score: float
    distance_km: float
    eta_min: float
    occupancy_percent: float
    pediatric_er_score: float
    case_match_score: float
    reason: str
    polyline: List[List[float]]


class EmergencyHospitalResponse(BaseModel):
    recommended_hospital_id: int
    rankings: List[HospitalRankingItem]


class WhatIfRequest(BaseModel):
    bus_location: Coordinate
    attending_student_ids: List[int] = Field(min_length=1)
    traffic_multiplier: float = Field(1.0, ge=0.5, le=3.0)
    blocked_points: List[BlockedPoint] = Field(default_factory=list)

    @field_validator("attending_student_ids")
    @classmethod
    def validate_student_ids(cls, value):
        if len(value) != len(set(value)):
            raise ValueError("Öğrenci ID listesinde tekrar bulunamaz.")
        if any(student_id <= 0 for student_id in value):
            raise ValueError("Öğrenci ID değerleri pozitif olmalıdır.")
        return value



class ScenarioMetrics(BaseModel):
    distance_km: float
    duration_min: float
    estimated_fuel_liters: float


class ScenarioDelta(BaseModel):
    distance_diff_km: float
    duration_diff_min: float
    fuel_diff_liters: float


class WhatIfResponse(BaseModel):
    baseline: ScenarioMetrics
    scenario: ScenarioMetrics
    delta: ScenarioDelta
    recommendation: str


class NotificationItem(BaseModel):
    id: int
    timestamp: str
    target: Literal["veli", "okul_yonetimi", "hepsi"]
    category: Literal["acil_durum", "rota_degisimi", "durak_atlama"]
    message: str


class NotificationCreateRequest(BaseModel):
    target: Literal["veli", "okul_yonetimi", "hepsi"] = "hepsi"
    category: Literal["acil_durum", "rota_degisimi", "durak_atlama"] = "rota_degisimi"
    message: str


class AttendanceUpdateRequest(BaseModel):
    attending: bool

