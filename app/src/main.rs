use axum::{
    extract::State,
    http::StatusCode,
    response::IntoResponse,
    routing::{get, post},
    Json, Router,
};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use sqlx::{postgres::PgPoolOptions, FromRow, PgPool};
use std::env;
use tokio::net::TcpListener;
use tracing::{error, info};
use uuid::Uuid;

#[derive(Clone)]
struct AppState {
    db: PgPool,
}

#[derive(Serialize, FromRow)]
struct Deployment {
    id: Uuid,
    commit_hash: String,
    image_tag: String,
    environment: String,
    status: String,
    deployed_at: DateTime<Utc>,
}

#[derive(Deserialize)]
struct CreateDeployment {
    commit_hash: String,
    image_tag: String,
    environment: String,
    status: String,
}

#[derive(Serialize, FromRow)]
struct Alert {
    id: Uuid,
    source: String,
    severity: String,
    message: String,
    created_at: DateTime<Utc>,
}

#[derive(Deserialize)]
struct CreateAlert {
    source: String,
    severity: String,
    message: String,
}

#[derive(Serialize)]
struct DashboardResponse {
    service: &'static str,
    database_connected: bool,
    recent_deployments: Vec<Deployment>,
    recent_alerts: Vec<Alert>,
}

#[tokio::main]
async fn main() {
    dotenvy::dotenv().ok();
    tracing_subscriber::fmt::init();

    let database_url = env::var("DATABASE_URL")
        .expect("DATABASE_URL must be set (e.g. postgres://user:pass@localhost:5432/cloudguard)");

    let pool = PgPoolOptions::new()
        .max_connections(5)
        .connect(&database_url)
        .await
        .expect("Failed to connect to PostgreSQL");

    // Automatically run migrations on startup
    sqlx::migrate!("./migrations")
        .run(&pool)
        .await
        .expect("Failed to run database migrations");

    let state = AppState { db: pool };

    let app = Router::new()
        .route("/health", get(health_check))
        .route("/deployments", post(record_deployment))
        .route("/alerts", post(record_alert))
        .route("/dashboard", get(get_dashboard))
        .with_state(state);

    let port = env::var("PORT").unwrap_or_else(|_| "8080".to_string());
    let addr = format!("0.0.0.0:{}", port);
    info!("CloudGuard telemetry server listening on {}", addr);

    let listener = TcpListener::bind(&addr).await.unwrap();
    axum::serve(listener, app).await.unwrap();
}

// 1. ALB Health Check Endpoint
async fn health_check(State(state): State<AppState>) -> impl IntoResponse {
    match sqlx::query("SELECT 1").execute(&state.db).await {
        Ok(_) => (
            StatusCode::OK,
            Json(serde_json::json!({ "status": "healthy", "database": "connected" })),
        ),
        Err(err) => {
            error!("Health check DB query failed: {:?}", err);
            (
                StatusCode::SERVICE_UNAVAILABLE,
                Json(serde_json::json!({ "status": "unhealthy", "database": "disconnected" })),
            )
        }
    }
}

// 2. Jenkins CI/CD Deployment Tracker
async fn record_deployment(
    State(state): State<AppState>,
    Json(payload): Json<CreateDeployment>,
) -> impl IntoResponse {
    let id = Uuid::new_v4();
    let result = sqlx::query_as::<_, Deployment>(
        r#"
        INSERT INTO deployments (id, commit_hash, image_tag, environment, status)
        VALUES ($1, $2, $3, $4, $5)
        RETURNING id, commit_hash, image_tag, environment, status, deployed_at
        "#,
    )
    .bind(id)
    .bind(payload.commit_hash)
    .bind(payload.image_tag)
    .bind(payload.environment)
    .bind(payload.status)
    .fetch_one(&state.db)
    .await;

    match result {
        Ok(deployment) => (StatusCode::CREATED, Json(serde_json::json!(deployment))),
        Err(err) => {
            error!("Failed to insert deployment: {:?}", err);
            (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(serde_json::json!({ "error": "Failed to record deployment" })),
            )
        }
    }
}

// 3. AWS Lambda S3 Log Alert Receiver
async fn record_alert(
    State(state): State<AppState>,
    Json(payload): Json<CreateAlert>,
) -> impl IntoResponse {
    let id = Uuid::new_v4();
    let result = sqlx::query_as::<_, Alert>(
        r#"
        INSERT INTO alerts (id, source, severity, message)
        VALUES ($1, $2, $3, $4)
        RETURNING id, source, severity, message, created_at
        "#,
    )
    .bind(id)
    .bind(payload.source)
    .bind(payload.severity)
    .bind(payload.message)
    .fetch_one(&state.db)
    .await;

    match result {
        Ok(alert) => (StatusCode::CREATED, Json(serde_json::json!(alert))),
        Err(err) => {
            error!("Failed to insert alert: {:?}", err);
            (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(serde_json::json!({ "error": "Failed to record alert" })),
            )
        }
    }
}

// 4. Infrastructure Audit Dashboard
async fn get_dashboard(State(state): State<AppState>) -> impl IntoResponse {
    let deployments = sqlx::query_as::<_, Deployment>(
        "SELECT id, commit_hash, image_tag, environment, status, deployed_at FROM deployments ORDER BY deployed_at DESC LIMIT 10",
    )
    .fetch_all(&state.db)
    .await
    .unwrap_or_default();

    let alerts = sqlx::query_as::<_, Alert>(
        "SELECT id, source, severity, message, created_at FROM alerts ORDER BY created_at DESC LIMIT 10",
    )
    .fetch_all(&state.db)
    .await
    .unwrap_or_default();

    let response = DashboardResponse {
        service: "CloudGuard Infrastructure Telemetry API",
        database_connected: true,
        recent_deployments: deployments,
        recent_alerts: alerts,
    };

    (StatusCode::OK, Json(response))
}

