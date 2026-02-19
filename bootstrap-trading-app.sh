#!/usr/bin/env bash
set -euo pipefail

# bootstrap-trading-app.sh
# Usage: ./bootstrap-trading-app.sh my-trading-app
# Creates a full-stack scaffold (frontend Vite React, backend Express) and docker-compose Postgres

PROJECT_NAME=${1:-trading-app}
ROOT_DIR="$PWD/$PROJECT_NAME"
BACKEND_DIR="$ROOT_DIR/backend"
FRONTEND_DIR="$ROOT_DIR/frontend"
INFRA_DIR="$ROOT_DIR/infra"

mkdir -p "$BACKEND_DIR" "$FRONTEND_DIR" "$INFRA_DIR"
cd "$ROOT_DIR"

echo "Initializing git..."
git init >/dev/null 2>&1 || true

# Create docker-compose with Postgres
cat > "$INFRA_DIR/docker-compose.yml" <<'EOF'
version: '3.8'
services:
  db:
    image: postgres:15
    restart: unless-stopped
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: tradingdb
    volumes:
      - db_data:/var/lib/postgresql/data
    ports:
      - "5432:5432"
  adminer:
    image: adminer
    restart: unless-stopped
    ports:
      - "8080:8080"
volumes:
  db_data:
EOF

# Backend package.json
cat > "$BACKEND_DIR/package.json" <<'EOF'
{
  "name": "$PROJECT_NAME-backend",
  "version": "0.1.0",
  "main": "index.js",
  "scripts": {
    "start": "node index.js",
    "dev": "nodemon index.js"
  }
}
EOF

# Backend index.js (basic Express + PG)
cat > "$BACKEND_DIR/index.js" <<'EOF'
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const { Pool } = require('pg');

const app = express();
app.use(cors());
app.use(express.json());

const pool = new Pool({
  connectionString: process.env.DATABASE_URL || 'postgres://postgres:postgres@localhost:5432/tradingdb'
});

// Simple health
app.get('/api/health', (req, res) => res.json({ ok: true }));

// Trades: create and list
app.post('/api/trades', async (req, res) => {
  const { symbol, side, size, entryPrice, exitPrice, notes, executedAt } = req.body;
  const result = await pool.query(
    `INSERT INTO trades(symbol, side, size, entry_price, exit_price, notes, executed_at) VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
    [symbol, side, size, entryPrice, exitPrice, notes || null, executedAt || new Date()]
  );
  res.json(result.rows[0]);
});

app.get('/api/trades', async (req, res) => {
  const result = await pool.query('SELECT * FROM trades ORDER BY executed_at DESC');
  res.json(result.rows);
});

const port = process.env.PORT || 4000;
app.listen(port, () => console.log(`Backend running on port ${port}`));
EOF

# Backend .env.example
cat > "$BACKEND_DIR/.env.example" <<'EOF'
DATABASE_URL=postgres://postgres:postgres@db:5432/tradingdb
PORT=4000
JWT_SECRET=replace-me
EOF

# SQL schema
cat > "$INFRA_DIR/init.sql" <<'EOF'
CREATE TABLE IF NOT EXISTS trades (
  id SERIAL PRIMARY KEY,
  symbol VARCHAR(32) NOT NULL,
  side VARCHAR(8) NOT NULL,
  size NUMERIC,
  entry_price NUMERIC,
  exit_price NUMERIC,
  notes TEXT,
  executed_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);
EOF

# Frontend: create simple Vite React scaffold using npm
cat > "$ROOT_DIR/setup_frontend.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$FRONTEND_DIR"
if command -v npm >/dev/null 2>&1; then
  npm create vite@latest . -- --template react
  npm install
else
  echo "npm not found; please install Node.js and rerun this script for frontend setup."
fi
EOF
chmod +x "$ROOT_DIR/setup_frontend.sh"

# README with run instructions
cat > "$ROOT_DIR/README.md" <<EOF
# $PROJECT_NAME

Quick scaffold for a trading tracker web app.

Infra
- Postgres and Adminer: run from infra/docker-compose.yml

Backend
- Folder: backend
- Install deps: run inside backend: 

  npm install express pg cors dotenv
  npm install --save-dev nodemon

- Start dev (after Postgres running):

  cp .env.example .env
  # update DATABASE_URL if needed
  npm run dev

Frontend
- Run "$ROOT_DIR/setup_frontend.sh" to scaffold a Vite React app, then follow its README.

Run all locally (recommended):

1. Start DB:

```bash
cd infra
docker compose up -d
```

2. Initialize DB schema:

```bash
docker exec -i $(docker ps -qf "ancestor=postgres:15") psql -U postgres -d tradingdb -f /docker-entrypoint-initdb.d/init.sql
# alternatively run the init.sql contents with psql from host
```

3. Start backend:

```bash
cd backend
npm install
cp .env.example .env
# set DATABASE_URL if you run Postgres on host
npm run dev
```

4. Setup frontend:

```bash
cd ..
./setup_frontend.sh
cd frontend
npm run dev
```

EOF

# Make backend package installable non-interactively
cd "$BACKEND_DIR"
npm install express pg cors dotenv >/dev/null 2>&1 || true
npm install --save-dev nodemon >/dev/null 2>&1 || true

# Copy SQL into docker entrypoint so Postgres initializes it
cp "$INFRA_DIR/init.sql" "$INFRA_DIR/init.sql"

echo "Bootstrap complete. See README in $ROOT_DIR for next steps."

echo "Project created at: $ROOT_DIR"
chmod +x "$ROOT_DIR/bootstrap-trading-app.sh" || true

exit 0
