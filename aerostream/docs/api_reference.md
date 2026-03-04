# API Reference

The AeroStream backend API runs on port `8000` and manages the lifecycle of
drone streams.  It generates stream keys, constructs ingest and playback URLs,
and tracks active streams.

**Base URL:** `http://VM_IP:8000`

---

## Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/api/streams` | Create a new stream |
| `GET` | `/api/streams` | List all active streams |
| `GET` | `/api/streams/{stream_id}` | Get a single stream |
| `DELETE` | `/api/streams/{stream_id}` | Delete a stream |
| `GET` | `/health` | Health check |

---

## POST /api/streams

Create a new stream.  Generates a cryptographically random stream key and
returns the RTMP ingest URL and viewer playback URLs.

### Request

```http
POST /api/streams HTTP/1.1
Content-Type: application/json

{
  "stream_id": "drone_m400_01"
}
```

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `stream_id` | string | Yes | Human-readable identifier (1–128 chars). Must be unique across active streams. |

### Response — 201 Created

```json
{
  "stream_id": "drone_m400_01",
  "stream_key": "a3f8c9d1e2b4567890abcdef12345678",
  "rtmp_ingest": "rtmp://34.120.88.21:1935/live/a3f8c9d1e2b4567890abcdef12345678",
  "rtsp_playback": "rtsp://34.120.88.21:8554/a3f8c9d1e2b4567890abcdef12345678",
  "webrtc_playback": "http://34.120.88.21:8889/a3f8c9d1e2b4567890abcdef12345678",
  "status": "active",
  "created_at": "2026-03-04T12:00:00+00:00"
}
```

| Field | Type | Description |
|-------|------|-------------|
| `stream_id` | string | The identifier you provided. |
| `stream_key` | string | Randomly generated key (32 hex characters). Use this in OBS. |
| `rtmp_ingest` | string | Full RTMP URL for OBS Studio. |
| `rtsp_playback` | string | RTSP URL for VLC / ffplay viewers. |
| `webrtc_playback` | string | WebRTC URL for browser viewers. |
| `status` | string | Always `"active"` on creation. |
| `created_at` | string | ISO 8601 timestamp (UTC). |

### Response — 409 Conflict

Returned if a stream with the same `stream_id` already exists.

```json
{
  "detail": "Stream 'drone_m400_01' already exists"
}
```

### Example

```bash
curl -X POST http://34.120.88.21:8000/api/streams \
  -H "Content-Type: application/json" \
  -d '{"stream_id": "drone_m400_01"}'
```

---

## GET /api/streams

List all active streams.

### Request

```http
GET /api/streams HTTP/1.1
```

No request body or query parameters.

### Response — 200 OK

```json
{
  "count": 2,
  "streams": [
    {
      "stream_id": "drone_m400_01",
      "stream_key": "a3f8c9d1e2b4567890abcdef12345678",
      "rtmp_ingest": "rtmp://34.120.88.21:1935/live/a3f8c9d1e2b4567890abcdef12345678",
      "rtsp_playback": "rtsp://34.120.88.21:8554/a3f8c9d1e2b4567890abcdef12345678",
      "webrtc_playback": "http://34.120.88.21:8889/a3f8c9d1e2b4567890abcdef12345678",
      "status": "active",
      "created_at": "2026-03-04T12:00:00+00:00"
    },
    {
      "stream_id": "drone_m30_02",
      "stream_key": "b7e2a1c3f456789012345678abcdef90",
      "rtmp_ingest": "rtmp://34.120.88.21:1935/live/b7e2a1c3f456789012345678abcdef90",
      "rtsp_playback": "rtsp://34.120.88.21:8554/b7e2a1c3f456789012345678abcdef90",
      "webrtc_playback": "http://34.120.88.21:8889/b7e2a1c3f456789012345678abcdef90",
      "status": "active",
      "created_at": "2026-03-04T12:05:00+00:00"
    }
  ]
}
```

### Example

```bash
curl http://34.120.88.21:8000/api/streams
```

---

## GET /api/streams/{stream_id}

Get the details of a single stream.

### Request

```http
GET /api/streams/drone_m400_01 HTTP/1.1
```

| Parameter | Location | Type | Description |
|-----------|----------|------|-------------|
| `stream_id` | Path | string | The stream identifier. |

### Response — 200 OK

```json
{
  "stream_id": "drone_m400_01",
  "stream_key": "a3f8c9d1e2b4567890abcdef12345678",
  "rtmp_ingest": "rtmp://34.120.88.21:1935/live/a3f8c9d1e2b4567890abcdef12345678",
  "rtsp_playback": "rtsp://34.120.88.21:8554/a3f8c9d1e2b4567890abcdef12345678",
  "webrtc_playback": "http://34.120.88.21:8889/a3f8c9d1e2b4567890abcdef12345678",
  "status": "active",
  "created_at": "2026-03-04T12:00:00+00:00"
}
```

### Response — 404 Not Found

```json
{
  "detail": "Stream 'drone_m400_01' not found"
}
```

### Example

```bash
curl http://34.120.88.21:8000/api/streams/drone_m400_01
```

---

## DELETE /api/streams/{stream_id}

Delete a stream.  This removes it from the backend's active stream list.
Note that MediaMTX will continue serving the stream if OBS is still publishing;
deleting a stream in the backend does not disconnect OBS.

### Request

```http
DELETE /api/streams/drone_m400_01 HTTP/1.1
```

| Parameter | Location | Type | Description |
|-----------|----------|------|-------------|
| `stream_id` | Path | string | The stream identifier. |

### Response — 200 OK

```json
{
  "stream_id": "drone_m400_01",
  "deleted": true
}
```

### Response — 404 Not Found

```json
{
  "detail": "Stream 'drone_m400_01' not found"
}
```

### Example

```bash
curl -X DELETE http://34.120.88.21:8000/api/streams/drone_m400_01
```

---

## GET /health

Liveness probe.  Returns the service name, version, and current timestamp.

### Request

```http
GET /health HTTP/1.1
```

### Response — 200 OK

```json
{
  "status": "healthy",
  "service": "AeroStream Backend",
  "version": "0.1.0",
  "timestamp": "2026-03-04T12:00:00+00:00"
}
```

### Example

```bash
curl http://34.120.88.21:8000/health
```

---

## Interactive Documentation

FastAPI automatically generates interactive API docs.  When the backend is
running, visit:

| Format | URL |
|--------|-----|
| Swagger UI | `http://VM_IP:8000/docs` |
| ReDoc | `http://VM_IP:8000/redoc` |
| OpenAPI JSON | `http://VM_IP:8000/openapi.json` |

---

## Environment Variables

The backend reads these environment variables to construct URLs:

| Variable | Default | Description |
|----------|---------|-------------|
| `VM_IP` | `127.0.0.1` | Public IP of the streaming VM |
| `PORT` | `8000` | Backend listen port |
| `RTMP_PORT` | `1935` | MediaMTX RTMP port |
| `RTSP_PORT` | `8554` | MediaMTX RTSP port |
| `WEBRTC_PORT` | `8889` | MediaMTX WebRTC port |
| `STREAM_KEY_LENGTH` | `16` | Bytes of randomness (hex-encoded → 32 chars) |
| `LOG_LEVEL` | `INFO` | Logging verbosity |

---

## Error Responses

All error responses follow this format:

```json
{
  "detail": "Human-readable error message"
}
```

| Status Code | Meaning |
|-------------|---------|
| 201 | Stream created successfully |
| 200 | Request successful |
| 404 | Stream not found |
| 409 | Stream ID already exists |
| 422 | Validation error (missing or invalid field) |
| 500 | Internal server error |
