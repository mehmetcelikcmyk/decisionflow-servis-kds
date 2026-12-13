from typing import Dict, List, Literal, Optional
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
    service_id: int = 1
    student_code: Optional[str] = None
    parent_name: Optional[str] = None
    parent_phone: Optional[str] = None
    boarded: bool = False
    boarded_time: Optional[str] = None
    blood_type: str = "A Rh+"
    health_tags: List[str] = Field(default_factory=list)
    health_note: str = ""
    emergency_contact_phone: str = ""


class School(BaseModel):
    name: str
    address: str
    lat: float
    lng: float


class ServiceProfile(BaseModel):
    id: int = 1
    invite_code: str = "GS-2742"
    driver_name: str
    plate: str
    driver_phone: str
    school_phone: str = "0342 321 45 00"
    capacity: int = Field(16, ge=4, le=55)
    school: School
    bus_location: Coordinate
    gps_accuracy: Optional[float] = None
    gps_speed_kmh: Optional[float] = None
    gps_updated_at: Optional[str] = None
    is_trip_active: bool = False


class DriverRegisterRequest(BaseModel):
    driver_name: str = Field(..., min_length=2)
    plate: str = Field(..., min_length=4)
    driver_phone: str = Field(..., min_length=7)
    pin: str = Field(..., min_length=4)
    capacity: int = Field(16, ge=4, le=55)
    school: School


class DriverLoginRequest(BaseModel):
    plate_or_phone: str = Field(..., min_length=2)
    pin: str = Field(..., min_length=4)


class DriverAuthResponse(BaseModel):
    service: ServiceProfile
    students: List[Student]


class ParentRegisterRequest(BaseModel):
    invite_code: str = Field(..., min_length=4)
    student_name: str = Field(..., min_length=2)
    parent_name: str = ""
    parent_phone: str = Field(..., min_length=7)
    pin: str = Field(..., min_length=4)
    stop_name: str = Field(..., min_length=2)
    lat: float = Field(..., ge=-90.0, le=90.0)
    lng: float = Field(..., ge=-180.0, le=180.0)
    blood_type: str = "A Rh+"
    health_tags: List[str] = Field(default_factory=list)
    health_note: str = ""
    emergency_contact_phone: str = ""


class ParentLoginRequest(BaseModel):
    phone_or_code: str = Field(..., min_length=2)
    pin: str = Field(..., min_length=4)


class ParentAuthResponse(BaseModel):
    student: Student
    service: ServiceProfile


class StudentCreateRequest(BaseModel):
    name: str = Field(..., min_length=2)
    stop_name: str = Field(..., min_length=2)
    lat: float = Field(..., ge=-90.0, le=90.0)
    lng: float = Field(..., ge=-180.0, le=180.0)
    parent_name: str = ""
    parent_phone: str = ""
    student_code: str = ""
    parent_pin: str = "1234"
    blood_type: str = "A Rh+"
    health_tags: List[str] = Field(default_factory=list)
    health_note: str = ""
    emergency_contact_phone: str = ""
    service_id: int = 1


class StudentUpdateRequest(BaseModel):
    name: Optional[str] = None
    stop_name: Optional[str] = None
    lat: Optional[float] = Field(None, ge=-90.0, le=90.0)
    lng: Optional[float] = Field(None, ge=-180.0, le=180.0)
    attending: Optional[bool] = None
    boarded: Optional[bool] = None
    boarded_time: Optional[str] = None
    parent_name: Optional[str] = None
    parent_phone: Optional[str] = None
    blood_type: Optional[str] = None
    health_tags: Optional[List[str]] = None
    health_note: Optional[str] = None
    emergency_contact_phone: Optional[str] = None


class ServiceSettingsUpdateRequest(BaseModel):
    driver_name: Optional[str] = None
    driver_phone: Optional[str] = None
    school_phone: Optional[str] = None
    capacity: Optional[int] = Field(None, ge=4, le=55)
    school: Optional[School] = None
    is_trip_active: Optional[bool] = None


class BusLocationUpdateRequest(BaseModel):
    lat: float = Field(..., ge=-90.0, le=90.0)
    lng: float = Field(..., ge=-180.0, le=180.0)
    accuracy: Optional[float] = None
    speed_kmh: Optional[float] = None
    is_trip_active: Optional[bool] = None
    service_id: int = 1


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
    students: Optional[List[Student]] = None
    school: Optional[School] = None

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
    category: Literal["acil_durum", "rota_degisimi", "durak_atlama", "sefer_bildirimi"]
    message: str
    student_id: Optional[int] = None
    service_id: int = 1


class NotificationCreateRequest(BaseModel):
    target: Literal["veli", "okul_yonetimi", "hepsi"] = "hepsi"
    category: Literal[
        "acil_durum", "rota_degisimi", "durak_atlama", "sefer_bildirimi"
    ] = "rota_degisimi"
    message: str
    student_id: Optional[int] = None
    service_id: int = 1


class AttendanceUpdateRequest(BaseModel):
    attending: bool


class LiveServiceStateResponse(BaseModel):
    service: ServiceProfile
    students: List[Student]
    notifications: List[NotificationItem]
