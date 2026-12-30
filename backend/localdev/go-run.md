```bash
cd backend
go mod tidy
go run ./cmd/server
```

Backend listens on `http://localhost:8080`. Set `DB_URL` to your local
PostgreSQL connection string before starting the server.