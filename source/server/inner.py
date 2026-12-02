"""
Blockymods / MCPEOnline Game Backend — Flask + JSON DB
Auto-creates users on first request.
pip install flask
python app.py
"""
# Resolve static assets from <project>/static (not source/static).
from pathlib import Path
_PROJECT_ROOT = next(
    (parent for parent in Path(__file__).resolve().parents if (parent / "static").is_dir()),
    Path(__file__).resolve().parent,
)
STATIC_DIR = _PROJECT_ROOT / "static"



from flask import Flask, request, jsonify
import json, os, uuid, time

app = Flask(__name__)
DB_FILE = "db.json"

# ─── DB ──────────────────────────────────────────────────────────────────────

def load_db():
    if not os.path.exists(DB_FILE):
        _save_db({"users": {}, "mails": {}, "reports": {}, "games": {}})
    with open(DB_FILE) as f:
        return json.load(f)

def _save_db(db):
    with open(DB_FILE, "w") as f:
        json.dump(db, f, indent=2)

def get_or_create_user(db, user_id):
    uid = str(user_id)
    if uid not in db["users"]:
        db["users"][uid] = {
            "userId":        uid, "nickName": "Not saved :wires:",
            # MCPEOnline
            "vip": 0, "spp": 0, "lv": 1, "att": 10, "def": 10,
            "heal": 100, "title": "", "clanId": "", "clanName": "", "classes": 0,
            # Blockymods
            "role": 0, "propsId": [],
            # Economy
            "golds": 0, "diamonds": 0, "clanGolds": 0, "available": 999999, "hasGet": 0, "adSwitch": 1,
            # Exp / Season
            "level": 1, "experience": 0, "expGetToday": 0,
            "seasonIntegral": 0,
            "totalGamesPlayed": 0,
            "totalKills": 0,
            "totalWins": 0,
            "createdAt": int(time.time()),
        }
        _save_db(db)
    return db["users"][uid]

def ok(data=None):
    return jsonify({"code": 1, "data": data})

def fail(msg="error"):
    return jsonify({"code": 0, "msg": msg}), 400

# ─── Reward Engine ────────────────────────────────────────────────────────────
#
#  Called at end of every game. Single source of truth for all reward maths.
#  Returns a breakdown dict that every endpoint can hand back to the client.
#
# Tuning knobs (edit these):
BASE_EXP_PER_KILL   = 8
BASE_GOLD_PER_KILL  = 5
WIN_EXP_BONUS       = 60
WIN_GOLD_BONUS      = 40
PARTICIPATION_EXP   = 15   # just for showing up
PARTICIPATION_GOLD  = 10
EXP_PER_LEVEL       = 150  # flat curve for now

RANK_EXP_TABLE = {          # position → bonus exp
    1: 120, 2: 90, 3: 70, 4: 50, 5: 35,
    6: 25,  7: 20, 8: 15, 9: 10, 10: 5,
}

RANK_INTEGRAL_TABLE = {     # position → season integral
    1: 50, 2: 35, 3: 25, 4: 15, 5: 10,
    6: 7,  7: 5,  8: 3,  9: 2,  10: 1,
}

def calculate_game_rewards(user, kills, is_winner, rank, game_time_seconds,
                            game_type="default", extra_gold=0):
    """
    Pure calculation — does NOT touch the DB.
    Returns a reward_breakdown dict.
    """
    kills     = max(0, int(kills))
    rank      = max(1, int(rank))
    game_time = max(0, int(game_time_seconds))

    # ── EXP ──────────────────────────────────────────────────────────────────
    kill_exp   = kills * BASE_EXP_PER_KILL
    win_exp    = WIN_EXP_BONUS if is_winner else 0
    rank_exp   = RANK_EXP_TABLE.get(rank, 0)
    part_exp   = PARTICIPATION_EXP

    # Time bonus: +1 exp per 30 seconds survived (max 30 bonus exp)
    time_exp   = min(30, game_time // 30)

    total_exp  = kill_exp + win_exp + rank_exp + part_exp + time_exp

    # ── GOLD ─────────────────────────────────────────────────────────────────
    kill_gold  = kills * BASE_GOLD_PER_KILL
    win_gold   = WIN_GOLD_BONUS if is_winner else 0
    part_gold  = PARTICIPATION_GOLD

    total_gold = kill_gold + win_gold + part_gold + extra_gold

    # ── SEASON INTEGRAL ──────────────────────────────────────────────────────
    integral   = RANK_INTEGRAL_TABLE.get(rank, 0) + (kills // 3)

    # ── LEVEL UP CHECK ───────────────────────────────────────────────────────
    old_level  = user["level"]
    old_exp    = user["experience"]
    new_exp    = old_exp + total_exp
    new_level  = 1 + new_exp // EXP_PER_LEVEL
    leveled_up = new_level > old_level

    return {
        "exp": {
            "fromKills":       kill_exp,
            "fromWin":         win_exp,
            "fromRank":        rank_exp,
            "fromParticipation": part_exp,
            "fromTime":        time_exp,
            "total":           total_exp,
        },
        "gold": {
            "fromKills":       kill_gold,
            "fromWin":         win_gold,
            "fromParticipation": part_gold,
            "extra":           extra_gold,
            "total":           total_gold,
        },
        "seasonIntegral":      integral,
        "levelBefore":         old_level,
        "levelAfter":          new_level,
        "leveledUp":           leveled_up,
        "expBefore":           old_exp,
        "expAfter":            new_exp,
        "rank":                rank,
        "kills":               kills,
        "isWinner":            is_winner,
        "gameType":            game_type,
    }

def apply_rewards(db, user_id, breakdown):
    """Write the calculated rewards into the DB."""
    user = db["users"][user_id]
    g    = breakdown["gold"]["total"]
    e    = breakdown["exp"]["total"]
    i    = breakdown["seasonIntegral"]

    user["golds"]          += g
    user["available"]       = user["golds"]
    user["hasGet"]         += g
    user["experience"]      = breakdown["expAfter"]
    user["level"]           = breakdown["levelAfter"]
    user["expGetToday"]    += e
    user["seasonIntegral"] += i
    user["totalKills"]     += breakdown["kills"]
    user["totalGamesPlayed"] += 1
    if breakdown["isWinner"]:
        user["totalWins"]  += 1

# ═══════════════════════════════════════════════════════════════════════════════
#  ROUTES
# ═══════════════════════════════════════════════════════════════════════════════

# ─── MCPEOnline ──────────────────────────────────────────────────────────────

@app.route("/minigame/i/api/<version>/user-details/<user_id>", methods=["GET"])
def mcpe_user_attr(version, user_id):
    db   = load_db()
    user = get_or_create_user(db, user_id)
    return ok({
        "id": user_id, "vip": user["vip"], "spp": user["spp"],
        "lv": user["lv"], "att": user["att"], "def": user["def"],
        "heal": user["heal"], "title": user["title"],
        "clanId": user["clanId"], "clanName": user["clanName"],
        "classes": user["classes"],
    })

@app.route("/minigame/api/<version>/rewards/<gametype>/<user_id>", methods=["POST"])
def mcpe_reward(version, gametype, user_id):
    """MCPEOnline end-of-game reward."""
    db   = load_db()
    user = get_or_create_user(db, user_id)
    body = request.get_json(silent=True) or {}

    kills     = int(request.args.get("kill",     body.get("kills",    0)))
    is_winner = request.args.get("isWinner", str(body.get("isWinner", False))).lower() == "true"
    rank      = int(body.get("rank", 99))
    game_time = int(body.get("gameTime", 0))

    breakdown = calculate_game_rewards(user, kills, is_winner, rank, game_time, gametype)
    apply_rewards(db, str(user_id), breakdown)
    _save_db(db)

    return ok({
        "gain_exp":    breakdown["exp"]["total"],
        "gain_gold":   breakdown["gold"]["total"],
        "use_energy":  10,
        "breakdown":   breakdown,
    })

@app.route("/minigame/api/<version>/ranks/<gametype>", methods=["POST"])
def mcpe_post_result(version, gametype):
    body = request.get_json(silent=True) or {}
    return ok({"saved": True})

# ─── Blockymods User ─────────────────────────────────────────────────────────

@app.route("/user/api/v1/inner/user/details", methods=["GET"])
def blockymods_user_attr():
    user_id  = request.args.get("userId", "")
    game_id  = request.args.get("gameId", "")
    db       = load_db()
    user     = get_or_create_user(db, user_id)
    return ok({
        "userId": user_id, "clanName": user["clanName"],
        "role": user["role"], "propsId": user["propsId"],
    })

@app.route("/user/api/v1/inner/simple-info", methods=["GET"])
def blockymods_user_infos():
    id_list = request.args.get("userIdList", "")
    ids     = [i.strip() for i in id_list.split(",") if i.strip()]
    db      = load_db()
    result  = []
    for uid in ids:
        u = get_or_create_user(db, uid)
        result.append({"userId": uid, "lv": u["lv"], "clanName": u["clanName"]})
    _save_db(db)
    return ok(result)

# ─── Blockymods Game Settlement (main end-of-game endpoint) ──────────────────

@app.route("/game/api/v1/users/games/settlement", methods=["POST"])
def blockymods_settlement():
    """
    Main Blockymods end-of-game reward endpoint.
    Query params: gameId, userId
    Body JSON: { kills, isWinner, rank, gameTime, extraGold }
    """
    user_id   = request.args.get("userId", "")
    game_id   = request.args.get("gameId", "default")
    body      = request.get_json(silent=True) or {}

    kills     = int(body.get("kills", 0))
    is_winner = bool(body.get("isWinner", False))
    rank      = int(body.get("rank", 99))
    game_time = int(body.get("gameTime", 0))
    extra_gold= int(body.get("extraGold", 0))

    if not user_id:
        return fail("userId required")

    db   = load_db()
    user = get_or_create_user(db, user_id)

    breakdown = calculate_game_rewards(user, kills, is_winner, rank,
                                       game_time, game_id, extra_gold)
    apply_rewards(db, str(user_id), breakdown)

    # Log this game session
    session_id = str(uuid.uuid4())
    db["games"][session_id] = {
        "userId": user_id, "gameId": game_id,
        "timestamp": int(time.time()),
        **breakdown,
    }
    _save_db(db)

    u = db["users"][str(user_id)]
    return ok({
        "userId":          user_id,
        "golds":           u["golds"],
        "available":       u["available"],
        "hasGet":          u["hasGet"],
        "adSwitch":        u["adSwitch"],
        "level":           u["level"],
        "experience":      u["experience"],
        "seasonIntegral":  u["seasonIntegral"],
        "breakdown":       breakdown,
        "sessionId":       session_id,
    })

@app.route("/game/api/v1/users/games/settlement/golds", methods=["POST"])
def blockymods_gold_reward():
    user_id = request.args.get("userId", "")
    game_id = request.args.get("gameId", "default")
    golds   = int(request.args.get("golds", 0))

    db   = load_db()
    user = get_or_create_user(db, user_id)
    user["golds"]     += golds
    user["available"]  = user["golds"]
    user["hasGet"]    += golds
    _save_db(db)

    return ok({
        "userId":    user_id,
        "golds":     user["golds"],
        "available": user["available"],
        "hasGet":    user["hasGet"],
    })

@app.route("/game/api/v1/users/inner/games/settlement/list", methods=["POST"])
def blockymods_settlement_list():
    """Batch settlement for all players at game end."""
    items  = request.get_json(silent=True) or []
    db     = load_db()
    result = []

    for item in items:
        uid       = str(item.get("userId", ""))
        if not uid:
            continue
        user      = get_or_create_user(db, uid)
        kills     = int(item.get("kills", 0))
        is_winner = bool(item.get("isWinner", False))
        rank      = int(item.get("rank", 99))
        game_time = int(item.get("gameTime", 0))
        game_id   = item.get("gameId", "default")
        extra_g   = int(item.get("extraGold", 0))

        breakdown = calculate_game_rewards(user, kills, is_winner, rank,
                                           game_time, game_id, extra_g)
        apply_rewards(db, uid, breakdown)

        u = db["users"][uid]
        result.append({
            "userId":    uid,
            "golds":     u["golds"],
            "available": u["available"],
            "hasGet":    u["hasGet"],
            "adSwitch":  u["adSwitch"],
            "breakdown": breakdown,
        })

    _save_db(db)
    return ok(result)

# ─── Reports ─────────────────────────────────────────────────────────────────

@app.route("/game/api/v1/inner/users/games/reporting", methods=["POST"])
def blockymods_report():
    user_id = request.args.get("userId", "")
    body    = request.get_json(silent=True) or {}
    db      = load_db()
    get_or_create_user(db, user_id)
    entry   = {**body, "userId": user_id, "timestamp": int(time.time())}
    db["reports"] = db.get("reports", {})
    db["reports"].setdefault(user_id, []).append(entry)
    _save_db(db)
    return ok({"saved": True})

@app.route("/game/api/v1/inner/users/games/reporting/list", methods=["POST"])
def blockymods_report_list():
    items = request.get_json(silent=True) or []
    db    = load_db()
    db.setdefault("reports", {})
    for item in items:
        uid = str(item.get("userId", ""))
        if uid:
            item["timestamp"] = int(time.time())
            db["reports"].setdefault(uid, []).append(item)
    _save_db(db)
    return ok({"saved": True})

# ─── Exp ─────────────────────────────────────────────────────────────────────

@app.route("/activity/api/v1/inner/activity/games/settlement/rule", methods=["GET"])
def blockymods_exp_rule():
    game_id = request.args.get("gameId", "")
    return ok({
        "gameId":   game_id,
        "killExp":  BASE_EXP_PER_KILL,
        "winBonus": WIN_EXP_BONUS,
        "rankTable": RANK_EXP_TABLE,
        "participationExp": PARTICIPATION_EXP,
    })

@app.route("/activity/api/v1/inner/activity/games/user/exp", methods=["GET"])
def blockymods_user_exp():
    user_id = request.args.get("userId", "")
    db      = load_db()
    user    = get_or_create_user(db, user_id)
    return ok({
        "userId":      user_id,
        "level":       user["level"],
        "experience":  user["experience"],
        "expGetToday": user["expGetToday"],
    })

@app.route("/activity/api/v1/inner/activity/games/records", methods=["POST"])
def blockymods_save_exp():
    records = request.get_json(silent=True) or []
    db      = load_db()
    for r in records:
        uid  = str(r.get("userId", ""))
        exp  = int(r.get("exp", 0))
        user = get_or_create_user(db, uid)
        user["experience"]  += exp
        user["expGetToday"] += exp
        user["level"]        = 1 + user["experience"] // EXP_PER_LEVEL
    _save_db(db)
    return ok({"saved": True})

@app.route("/gameaide/api/v1/inner/user/segment/integral", methods=["POST"])
def blockymods_save_honor():
    records = request.get_json(silent=True) or []
    db      = load_db()
    for r in records:
        uid  = str(r.get("userId", ""))
        pts  = int(r.get("integral", 0))
        user = get_or_create_user(db, uid)
        user["seasonIntegral"] += pts
    _save_db(db)
    return ok({"saved": True})

# ─── Season ───────────────────────────────────────────────────────────────────

@app.route("/gameaide/api/v1/inner/user/segment/info", methods=["GET"])
def blockymods_season_info():
    user_id    = request.args.get("userId", "")
    game_id    = request.args.get("gameId", "")
    last_season= request.args.get("lastSeason", "0") == "1"
    db         = load_db()
    user       = get_or_create_user(db, user_id)
    return ok({
        "userId":    user_id,
        "gameId":    game_id,
        "integral":  user["seasonIntegral"],
        "lastSeason": last_season,
        "rank":      999,
    })

@app.route("/gameaide/api/v1/inner/segment/integral/reward", methods=["POST"])
def blockymods_season_reward():
    user_id = request.args.get("userId", "")
    game_id = request.args.get("gameId", "")
    db      = load_db()
    user    = get_or_create_user(db, user_id)
    integral      = user.get("seasonIntegral", 0)
    reward_gold   = integral * 2
    user["golds"] += reward_gold
    user["seasonIntegral"] = 0
    _save_db(db)
    return ok({"rewardGold": reward_gold, "integralSpent": integral})

# ─── Mails ───────────────────────────────────────────────────────────────────

@app.route("/gameaide/api/v1/inner/game/mails", methods=["GET"])
def check_mails():
    user_id   = request.args.get("userId", "")
    game_type = request.args.get("gameType", "")
    db        = load_db()
    get_or_create_user(db, user_id)
    mails = [
        m for m in db.get("mails", {}).values()
        if m["toUser"] == user_id and m["status"] != "DELETED"
        and (not game_type or m.get("gameType") == game_type)
    ]
    return ok(mails)

@app.route("/gameaide/api/v1/inner/game/mails", methods=["POST"])
def send_mail():
    body    = request.get_json(silent=True) or {}
    db      = load_db()
    get_or_create_user(db, str(body.get("fromUser", "server")))
    get_or_create_user(db, str(body.get("toUser", "")))
    mail_id = str(uuid.uuid4())
    db["mails"][mail_id] = {
        "id":       mail_id,
        "fromUser": body.get("fromUser", ""),
        "toUser":   body.get("toUser", ""),
        "mailType": body.get("mailType", ""),
        "title":    body.get("title", ""),
        "content":  body.get("content", ""),
        "gameType": body.get("gameType", ""),
        "status":   "UNREAD",
        "createdAt": int(time.time()),
    }
    _save_db(db)
    return ok({"id": mail_id})

@app.route("/gameaide/api/v1/inner/game/mails/<mail_id>/status", methods=["POST"])
def update_mail(mail_id):
    body   = request.get_json(silent=True) or {}
    status = body.get("status", "READ")
    db     = load_db()
    if mail_id not in db.get("mails", {}):
        return fail("Mail not found")
    db["mails"][mail_id]["status"] = status
    _save_db(db)
    return ok({"id": mail_id, "status": status})

# ─── Msg ─────────────────────────────────────────────────────────────────────

@app.route("/gameaide/api/v1/inner/msg/send", methods=["POST"])
def send_msg():
    body = request.get_json(silent=True) or {}
    return ok({"sent": True, "targets": body.get("targetIds", [])})

@app.route("/pay/i/api/v1/wealth/users/<user_id>", methods=["GET"])
def get_user_money(user_id):
    db   = load_db()
    user = get_or_create_user(db, user_id)
    return ok({
        "userId":   user_id,
        "golds":    user["golds"],
        "diamonds": user["diamonds"],
    })


# ── buyGoods / buyRespawn / buyChangeActor / pay ──────────────────────────────
# C++: PAY_ORDER_URL = "{url}/pay/api/v1/pay/users/purchase/game/props"
# Body: { currency, gameId, propsId, quantity, userId }

@app.route("/pay/api/v1/pay/users/purchase/game/props", methods=["POST"])
def purchase_props():
    body      = request.get_json(silent=True) or {}
    user_id   = str(body.get("userId", ""))
    currency  = int(body.get("currency", 1))   # 1 = diamonds, 2 = golds
    props_id  = int(body.get("propsId", 0))
    quantity  = int(body.get("quantity", 0))
    game_id   = body.get("gameId", "")

    if not user_id or quantity <= 0:
        return fail("invalid request")

    db   = load_db()
    user = get_or_create_user(db, user_id)

    # Check balance
    wallet_key = "diamonds" if currency == 1 else "golds"
    if user[wallet_key] < quantity:
        return fail("insufficient funds")

    # Deduct & create order
    user[wallet_key] -= quantity
    _save_db(db)

    dbz   = load_db()
    userz = get_or_create_user(dbz, user_id)
    reply = {
        "userId":   user_id,
        "propsId":  props_id,
        "quantity": quantity,
        "balance":  userz[wallet_key],
        "diamonds": userz["diamonds"],
        "golds": userz["golds"],
    }
    print(reply)
    return ok(reply)


# ── resumeOrder ───────────────────────────────────────────────────────────────
# C++: RESUME_ORDER_URL = "{url}/pay/api/v1/pay/users/game/props/billings"
# Query param: orderId

@app.route("/pay/api/v1/pay/users/game/props/billings", methods=["PUT"])
def resume_order():
    order_id = request.args.get("orderId", "")
    db       = load_db()

    if order_id not in db.get("orders", {}):
        return fail("order not found")

    order = db["orders"][order_id]
    if order["status"] == "CANCELLED":
        return fail("order already cancelled")

    order["status"] = "COMPLETED"
    _save_db(db)
    return ok({"orderId": order_id, "status": "COMPLETED"})


# ── cancelOrder ───────────────────────────────────────────────────────────────
# C++: CANCEL_ORDER_URL = "{url}/pay/api/v1/pay/inner/users/game/props/billings/refund"
# Query param: orderId  (then reloads user money on success)

@app.route("/pay/api/v1/pay/inner/users/game/props/billings/refund", methods=["PUT"])
def cancel_order():
    order_id = request.args.get("orderId", "")
    db       = load_db()

    if order_id not in db.get("orders", {}):
        return fail("order not found")

    order = db["orders"][order_id]
    if order["status"] == "CANCELLED":
        return fail("already cancelled")

    # Refund
    user       = get_or_create_user(db, order["userId"])
    wallet_key = "diamonds" if order["currency"] == 1 else "golds"
    user[wallet_key] += order["quantity"]
    order["status"]   = "CANCELLED"
    _save_db(db)

    return ok({
        "orderId":  order_id,
        "userId":   order["userId"],
        "refunded": order["quantity"],
        "balance":  user[wallet_key],
    })


# ─── Debug ───────────────────────────────────────────────────────────────────

@app.route("/_debug/db")
def debug_db():
    return jsonify(load_db())

@app.route("/_debug/user/<user_id>")
def debug_user(user_id):
    db = load_db()
    return jsonify(get_or_create_user(db, user_id))

@app.route("/_debug/game-history/<user_id>")
def debug_game_history(user_id):
    db = load_db()
    history = [g for g in db.get("games", {}).values() if g.get("userId") == user_id]
    history.sort(key=lambda x: x.get("timestamp", 0), reverse=True)
    return jsonify(history)

# ─────────────────────────────────────────────────────────────────────────────

if __name__ == "__main__":
    app.run(host="127.0.0.1", port=7980, debug=False)
