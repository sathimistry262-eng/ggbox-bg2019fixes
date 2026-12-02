
# Resolve static assets from <project>/static (not source/static).
from pathlib import Path
_PROJECT_ROOT = next(
    (parent for parent in Path(__file__).resolve().parents if (parent / "static").is_dir()),
    Path(__file__).resolve().parent,
)
STATIC_DIR = _PROJECT_ROOT / "static"

from flask import Flask, request, jsonify, g
import sqlite3
from datetime import datetime
import time

app = Flask(__name__)

DATABASE = "game.db"

# ----------------------------
# DB PER REQUEST
# ----------------------------
def get_db():
    if "db" not in g:
        g.db = sqlite3.connect(DATABASE)
        g.db.row_factory = sqlite3.Row
        g.cur = g.db.cursor()

    return g.db, g.cur

@app.teardown_request
def close_db(_):
    db = g.pop("db", None)

    if db:
        db.commit()
        db.close()

# ----------------------------
# HELPERS
# ----------------------------
def ok(data=None):
    return jsonify({
        "code": 1,
        "message": "SUCCESS",
        "data": data
    })

def fail(msg="FAILED"):
    return jsonify({
        "code": 2,
        "message": msg,
        "data": None
    })

# ----------------------------
# SAFE TABLE NAME
# ----------------------------
def safe_table(name):
    return "".join(c for c in name if c.isalnum() or c == "_")

# ----------------------------
# INIT TABLES
# ----------------------------
def init_tables(table, log_table):
    _, cur = get_db()

    cur.execute(f"""
        CREATE TABLE IF NOT EXISTS `{table}`(
            userId INTEGER,
            subkey INTEGER,
            data TEXT,
            UNIQUE(userId, subkey)
        )
    """)

    cur.execute(f"""
        CREATE TABLE IF NOT EXISTS `{log_table}`(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            userId INTEGER,
            serverInfo TEXT,
            gameType TEXT,
            dataAction TEXT,
            data TEXT,
            logTime TEXT
        )
    """)

    # leaderboard table
    cur.execute("""
        CREATE TABLE IF NOT EXISTS leaderboard(
            key TEXT,
            member TEXT,
            score INTEGER DEFAULT 0,
            expireTime INTEGER DEFAULT NULL,
            UNIQUE(key, member)
        )
    """)

def init_leaderboard():
    _, cur = get_db()
    cur.execute("""
        CREATE TABLE IF NOT EXISTS leaderboard(
            key TEXT,
            member TEXT,
            score INTEGER DEFAULT 0,
            expireTime INTEGER DEFAULT NULL,
            UNIQUE(key, member)
        )
    """)
# ----------------------------
# CLEAN EXPIRED RANKS
# ----------------------------
def cleanup_expired():
    now = int(time.time())

    _, cur = get_db()

    cur.execute("""
        DELETE FROM leaderboard
        WHERE expireTime IS NOT NULL
        AND expireTime < ?
    """, (now,))

# ----------------------------
# GET GAME DATA
# ----------------------------
@app.route("/api/v1/game/data", methods=["GET"])
def get_game_data():
    try:
        user_id = int(request.args["userId"])
        sub_key = int(request.args["subKey"])
        table = safe_table(request.args["tableName"])
    except:
        return fail("PARAM ERROR"), 400

    log_table = f"{table}_log"

    init_tables(table, log_table)

    _, cur = get_db()

    cur.execute(
        f"SELECT data FROM `{table}` WHERE userId=? AND subkey=?",
        (user_id, sub_key)
    )

    row = cur.fetchone()

    if not row:
        return ok(None)

    return ok({
        "userId": user_id,
        "subKey": sub_key,
        "data": row["data"]
    })

# ----------------------------
# POST GAME DATA
# ----------------------------
@app.route("/api/v1/game/data", methods=["POST"])
def post_game_data():
    table = request.args.get("tableName")

    if not table:
        return fail("NO TABLE"), 400

    table = safe_table(table)
    log_table = f"{table}_log"

    init_tables(table, log_table)

    items = request.get_json(force=True)

    _, cur = get_db()

    for it in items:
        cur.execute(
            f"""
            INSERT OR REPLACE INTO `{table}`
            (userId, subkey, data)
            VALUES (?, ?, ?)
            """,
            (
                it["userId"],
                it["subKey"],
                it["data"]
            )
        )

    return ok()

# ----------------------------
# POST GAME LOG
# ----------------------------
@app.route("/api/v1/game/log", methods=["POST"])
def post_game_log():
    table = request.args.get("tableName")

    if not table:
        return fail("NO TABLE"), 400

    table = safe_table(table)

    _, cur = get_db()

    logs = request.get_json(force=True)

    for log in logs:
        cur.execute(
            f"""
            INSERT INTO `{table}`(
                userId,
                serverInfo,
                gameType,
                dataAction,
                data,
                logTime
            )
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (
                log["userId"],
                log["serverInfo"],
                log["gameType"],
                log["dataAction"],
                log["data"],
                datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            )
        )

    return ok()

# ==============================
# GET ZSCORE
# ==============================
@app.route("/api/v1/game/rank", methods=["GET"])
def get_zscore():
    init_leaderboard()
    cleanup_expired()

    set_name = request.args.get("key")
    member = request.args.get("member")

    if not set_name or not member:
        return jsonify({
            "code": 3,
            "message": "PARAM ERROR",
            "data": None
        })

    _, cur = get_db()

    cur.execute("""
        SELECT score
        FROM leaderboard
        WHERE key=? AND member=?
    """, (set_name, member))

    row = cur.fetchone()

    if not row:
        return ok(None)

    score = row["score"]

    cur.execute("""
        SELECT COUNT(*) + 1 as rank
        FROM leaderboard
        WHERE key=? AND score > ?
    """, (set_name, score))

    rank = cur.fetchone()["rank"]

    return ok({
        "score": score,
        "rank": rank
    })

# ==============================
# POST ZINCRBY / ZREM
# ==============================
@app.route("/api/v1/game/rank", methods=["POST"])
def post_zincrby():
    init_leaderboard()
    cleanup_expired()

    try:
        data = request.get_json(force=True)
    except:
        return fail("PARAM ERROR"), 400

    _, cur = get_db()

    for item in data:
        key = item["key"]
        member = item["member"]
        count = int(item["count"])
        add = item["add"]

        if add:
            cur.execute("""
                INSERT INTO leaderboard
                (key, member, score)
                VALUES (?, ?, ?)

                ON CONFLICT(key, member)
                DO UPDATE SET
                score = score + excluded.score
            """, (key, member, count))

        else:
            cur.execute("""
                DELETE FROM leaderboard
                WHERE key=? AND member=?
            """, (key, member))

    return ok()

# ==============================
# PUT EXPIRE
# ==============================
@app.route("/api/v1/game/rank/expire", methods=["PUT"])
def put_expire():
    try:
        data = request.get_json(force=True)
    except:
        return fail("PARAM ERROR"), 400

    _, cur = get_db()

    for item in data:
        key = item["key"]
        expire_time = int(item["expireTime"])

        cur.execute("""
            UPDATE leaderboard
            SET expireTime=?
            WHERE key=?
        """, (expire_time, key))

    return ok()

# ==============================
# GET ZRANGE
# ==============================
@app.route("/api/v1/game/rank/list", methods=["GET"])
def get_zrange():
    init_leaderboard()
    cleanup_expired()

    set_name = request.args.get("key")

    if not set_name:
        return fail("PARAM ERROR"), 400

    start = int(request.args.get("start", 0))
    end = int(request.args.get("end", -1))

    limit = 999999 if end == -1 else (end - start + 1)

    _, cur = get_db()

    cur.execute("""
        SELECT member, score
        FROM leaderboard
        WHERE key=?
        ORDER BY score DESC
        LIMIT ? OFFSET ?
    """, (set_name, limit, start))

    rows = cur.fetchall()

    result = []

    for row in rows:
        result.append({
            "member": row["member"],
            "score": row["score"]
        })

    return ok(result)

# ----------------------------
# RUN
# ----------------------------
if __name__ == "__main__":
    print("✔ SQLite Game API running on port 8079")
    app.run("127.0.0.1", 8079)
