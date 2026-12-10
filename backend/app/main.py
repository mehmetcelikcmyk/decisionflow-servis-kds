from typing import List
import asyncio

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from . import database
from .kds_engine import (
    DEFAULT_CASE_WEIGHTS,
    build_route_waypoints,
    compute_stop_etas,
    estimate_fuel_liters,
    order_stops_nearest_neighbor,
    rank_hospitals_topsis,
)

from .models import (
    AttendanceUpdateRequest,
    EmergencyHospitalRequest,
    EmergencyHospitalResponse,
    NotificationCreateRequest,
    NotificationItem,
    OptimizeRouteRequest,
    OptimizeRouteResponse,
    ScenarioDelta,
    ScenarioMetrics,
    Student,
    WhatIfRequest,
    WhatIfResponse,
)
from .routing_service import OsrmRouteProvider

app = FastAPI(
    title="DecisionFlow Öğrenci Servisi KDS API",
    version="1.1.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

route_provider = OsrmRouteProvider()
_meta = database.init_db()


@app.get("/api/health")
async def health_check():
    return {
        "status": "ok",
        "city": _meta["city"],
        "database": "sqlite",
        "student_count": len(database.list_students()),
        "hospital_count": len(database.list_hospitals()),
    }


@app.get("/api/students")
async def get_students():
    school = database.get_school()
    students = database.list_students()
    return {
        "school": school.model_dump(),
        "default_bus_location": _meta["default_bus_location"],
        "students": [s.model_dump() for s in students],
    }


@app.patch("/api/students/{student_id}/attendance", response_model=Student)
async def update_attendance(student_id: int, req: AttendanceUpdateRequest):
    updated = database.update_student_attendance(student_id, req.attending)
    if updated is None:
        raise HTTPException(status_code=404, detail="Öğrenci bulunamadı.")

    status_text = "servisi kullanacak" if req.attending else "bugün gelmeyecek olarak işaretlendi"
    database.add_notification(
        target="okul_yonetimi",
        category="durak_atlama",
        message=f"{updated.name} ({updated.stop_name}) {status_text}.",
    )
    return updated


@app.get("/api/hospitals")
async def get_hospitals():
    hospitals = database.list_hospitals()
    return {"hospitals": [h.model_dump() for h in hospitals]}

@app.post("/api/route/optimize", response_model=OptimizeRouteResponse)
async def optimize_route(req: OptimizeRouteRequest):
    # Mobil uygulama okul ve ogrenci listesini gonderdiyse onu kullan, yoksa veritabani.
    school = req.school or database.get_school()
    all_students = req.students or database.list_students()

    attending_set = set(req.attending_student_ids)
    active_students = [s for s in all_students if s.id in attending_set]
    skipped_ids = [s.id for s in all_students if s.id not in attending_set]

    if not active_students:
        raise HTTPException(
            status_code=400,
            detail="En az bir öğrenci seçili olmalıdır.",
        )

    ordered_active = order_stops_nearest_neighbor(
        req.bus_location, active_students, school, req.blocked_points
    )
    active_waypoints = build_route_waypoints(
        req.bus_location,
        ordered_active,
        school,
        req.blocked_points,
    )
    ordered_all = order_stops_nearest_neighbor(
        req.bus_location, all_students, school, req.blocked_points
    )
    all_waypoints = build_route_waypoints(
        req.bus_location,
        ordered_all,
        school,
        req.blocked_points,
    )
    # Iki rota birbirinden bagimsiz oldugu icin ayni anda hesaplanir, bekleme yarilanir.
    active_route, all_route = await asyncio.gather(
        route_provider.get_route(active_waypoints),
        route_provider.get_route(all_waypoints),
    )

    # Yoğun trafik mesafeyi değiştirmez, tahmini süreyi artırır.
    heavy_traffic_count = sum(
        1 for point in req.blocked_points
        if point.type == "heavy_traffic"
    )
    heavy_traffic_delay_min = heavy_traffic_count * 2.5

    active_duration_min = (
        active_route.duration_min + heavy_traffic_delay_min
    )
    all_duration_min = (
        all_route.duration_min + heavy_traffic_delay_min
    )

    saved_min = round(
        max(all_duration_min - active_duration_min, 0.0), 1
    )
    saved_km = max(
        all_route.distance_km - active_route.distance_km, 0.0
    )
    saved_fuel = estimate_fuel_liters(saved_km)

    if skipped_ids:
        summary = (
            f"{len(skipped_ids)} gelmeyen öğrenci rotadan çıkarıldı, "
            f"{saved_min} dakika ve {saved_fuel} litre yakıt tasarrufu sağlandı."
        )
    else:
        summary = (
            f"Tüm {len(active_students)} öğrenci için "
            "en verimli güzergah oluşturuldu."
        )

    duration_scale = (
        active_duration_min / active_route.duration_min
        if active_route.duration_min > 0
        else 1.0
    )
    stop_eta, stop_dist = compute_stop_etas(
        active_waypoints,
        active_route.leg_durations_min,
        active_route.leg_distances_km,
        ordered_active,
        duration_scale,
    )

    return OptimizeRouteResponse(
        ordered_stop_ids=[s.id for s in ordered_active],
        skipped_student_ids=skipped_ids,
        total_distance_km=active_route.distance_km,
        total_duration_min=active_duration_min,
        saved_duration_min=saved_min,
        saved_fuel_liters=saved_fuel,
        provider=active_route.provider,
        polyline=active_route.polyline,
        summary_text=summary,
        stop_eta_minutes=stop_eta,
        stop_distance_km=stop_dist,
    )

@app.post("/api/emergency/hospital", response_model=EmergencyHospitalResponse)
async def select_emergency_hospital(req: EmergencyHospitalRequest):
    hospitals = database.list_hospitals()
    weights = req.weights or DEFAULT_CASE_WEIGHTS[req.emergency_type]
    rankings = await rank_hospitals_topsis(
        bus_location=req.bus_location,
        hospitals=hospitals,
        emergency_type=req.emergency_type,
        weights=weights,
        route_provider=route_provider,
    )
    top = rankings[0]
    database.add_emergency_log(
        emergency_type=req.emergency_type,
        recommended_hospital=top.name,
        topsis_score=top.topsis_score,
        eta_min=top.eta_min,
    )
    database.add_notification(
        target="hepsi",
        category="acil_durum",
        message=(
            f"Acil durum bildirimi {req.emergency_type}, servis "
            f"{top.name} yönüne çevrildi, tahmini varış {top.eta_min} dakika."
        ),
    )
    return EmergencyHospitalResponse(
        recommended_hospital_id=top.hospital_id,
        rankings=rankings,
    )


@app.get("/api/emergency/logs")
async def get_emergency_logs():
    return {"logs": database.list_emergency_logs()}

@app.post("/api/route/what-if", response_model=WhatIfResponse)
async def run_what_if_scenario(req: WhatIfRequest):
    school = database.get_school()
    all_students = database.list_students()
    attending_set = set(req.attending_student_ids)
    active_students = [s for s in all_students if s.id in attending_set]

    if not active_students:
        raise HTTPException(
            status_code=400,
            detail="Senaryo için en az bir öğrenci seçilmelidir.",
        )

    # Normal rota: herhangi bir engel yok.
    base_ordered = order_stops_nearest_neighbor(
        req.bus_location, active_students, school, []
    )
    base_waypoints = build_route_waypoints(
        req.bus_location,
        base_ordered,
        school,
        [],
    )
    base_res = await route_provider.get_route(base_waypoints)

    # Senaryo rotası: kapalı yollar için ara sapma noktaları.
    scen_ordered = order_stops_nearest_neighbor(
        req.bus_location, active_students, school, req.blocked_points
    )
    scen_waypoints = build_route_waypoints(
        req.bus_location,
        scen_ordered,
        school,
        req.blocked_points,
    )
    scen_res = await route_provider.get_route(scen_waypoints)

    # Yoğun trafik geçişe izin verir; yalnızca tahmini süreyi artırır.
    heavy_traffic_count = sum(
        1 for point in req.blocked_points
        if point.type == "heavy_traffic"
    )
    heavy_traffic_delay_min = heavy_traffic_count * 2.5

    scen_dist = round(scen_res.distance_km, 2)
    scen_dur = round(
        (scen_res.duration_min + heavy_traffic_delay_min)
        * req.traffic_multiplier,
        1,
    )

    baseline_metrics = ScenarioMetrics(
        distance_km=base_res.distance_km,
        duration_min=base_res.duration_min,
        estimated_fuel_liters=estimate_fuel_liters(base_res.distance_km),
    )
    scenario_metrics = ScenarioMetrics(
        distance_km=scen_dist,
        duration_min=scen_dur,
        estimated_fuel_liters=estimate_fuel_liters(scen_dist),
    )
    delta = ScenarioDelta(
        distance_diff_km=round(
            scenario_metrics.distance_km - baseline_metrics.distance_km, 2
        ),
        duration_diff_min=round(
            scenario_metrics.duration_min - baseline_metrics.duration_min, 1
        ),
        fuel_diff_liters=round(
            scenario_metrics.estimated_fuel_liters
            - baseline_metrics.estimated_fuel_liters,
            2,
        ),
    )

    if delta.duration_diff_min > 5.0:
        rec = (
            f"Gecikme {delta.duration_diff_min} dakika artıyor, "
            "alternatif yan yol güzergahına geçilmesi ve "
            "velilere bildirim atılması önerilir."
        )
    else:
        rec = (
            "Gecikme kritik eşik altında, "
            "mevcut optimize rota korunabilir."
        )

    return WhatIfResponse(
        baseline=baseline_metrics,
        scenario=scenario_metrics,
        delta=delta,
        recommendation=rec,
    )


@app.get("/api/notifications", response_model=List[NotificationItem])
async def list_notifications():
    return database.list_notifications()


@app.post("/api/notifications", response_model=NotificationItem)
async def create_notification(req: NotificationCreateRequest):
    return database.add_notification(
        target=req.target,
        category=req.category,
        message=req.message,
    )
