// gamelist service: game lists, game descriptions, game auth + dispatch.
const fs = require("fs");
const path = require("path");

const constants = require("@common/constants");
const logger = require("@common/logger");
const responses = require("@common/responses");
const webtoken = require("@common/webtoken");
const hostConfig = require("@config/host");
const GameAccount = require("@models/GameAccount");
const crypto = require("crypto");
const authConfig = require("@config/auth");

const DATA_DIR = path.join(__dirname, "data");
const DETAILS_DIR = path.join(constants.ROOT_DIRECTORY, "src", "config", "details");
const SERVERS_FILE = path.join(constants.ROOT_DIRECTORY, "src", "config", "gameservers.json");
const MAPS_DIR = path.join(constants.ROOT_DIRECTORY, "..", "static", "files", "games", "map");

// Any http://<ip>[:port] or http://__HOST__ inside the JSON files is replaced by the
// address the client used to reach this API, so no IP has to be edited by hand.
const HOST_RE = /http:\/\/(?:__HOST__|\d{1,3}(?:\.\d{1,3}){3})(?::\d+)?/g;

function hostOf(request) {
    const servers = readJson(SERVERS_FILE, {});
    if (servers.host) return servers.host;                    // manual override (ip[:port])
    if (request && request.headers && request.headers.host) return request.headers.host;
    return `${hostConfig.baseHost.replace(/^https?:\/\//, "")}:${hostConfig.apiPort}`;
}

function baseUrl(request) {
    return `http://${hostOf(request)}`;
}

function readJson(file, fallback) {
    try {
        return JSON.parse(fs.readFileSync(file, "utf8"));
    } catch (e) {
        if (fallback !== undefined) return fallback;
        throw e;
    }
}

// Read a JSON file and replace the host placeholder. Files are re-read on every
// request, so edits to the JSON files apply without restarting the server.
function readData(file, request) {
    const text = fs.readFileSync(file, "utf8").replace(HOST_RE, baseUrl(request));
    return JSON.parse(text);
}

function pagedList(list) {
    return {
        data: list,
        pageNo: 0,
        pageSize: list.length,
        totalPage: 0,
        totalSize: list.length
    };
}

function loadList(name, request) {
    return readData(path.join(DATA_DIR, `${name}.json`), request);
}

// GET /game/api/v1/games  -> full games list
async function getAllGames(request) {
    return responses.success(pagedList(loadList("allgames", request)));
}

// GET /game/api/:v/games/recommendation/type -> main tab (also "onlineTime" order)
async function getGamesByType(request) {
    let list = loadList("games", request);
    if (request.query.type === "onlineTime") list = list.slice().reverse();
    return responses.success(pagedList(list));
}

// GET /game/api/v2/games/recommendation -> shuffled recommendations
async function getRecommendation(request) {
    const list = loadList("games_r", request);
    for (let i = list.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [list[i], list[j]] = [list[j], list[i]];
    }
    return responses.success(list);
}

// GET /game/api/v1/games/ugc
async function getUgcGames(request) {
    return responses.success(pagedList(loadList("ugc", request)));
}

// Description file: config/details/<LANG>/<gameId>.json (RU is the default), else unknown.json
function findDetailsFile(gameId, language) {
    const langs = [];
    if (language) langs.push(String(language).slice(0, 2).toUpperCase());
    langs.push("RU");
    if (!/^[A-Za-z0-9_]+$/.test(gameId)) gameId = "unknown";    // no path tricks
    for (const lang of langs) {
        const f = path.join(DETAILS_DIR, lang, `${gameId}.json`);
        if (fs.existsSync(f)) return f;
    }
    return path.join(DETAILS_DIR, "RU", "unknown.json");
}

// GET /game/api/v2/games/:gameId -> game page (description, banner, screenshots)
async function getGameDetails(request) {
    const gameId = request.params.gameId;
    const self = readData(findDetailsFile(gameId, request.headers["language"]), request);
    return responses.success({
        appreciate: false,
        authorInfo: self.author,
        bannerPic: self.banner,
        currentPage: 0,
        currentSize: 0,
        gameBannerVideoInfos: [],
        gameCoverPic: self.pic,
        gameDetail: self.desc,
        gameId: gameId,
        gameMode: 0,
        gameName: self.name,
        gamePayInfo: {},
        gameTitle: self.name,
        gameTypes: self.tags,
        isNewEngine: self.eng,
        isOpenParty: self.party,
        isPay: self.pay,
        isRankOnline: self.rank,
        isShopOnline: self.shop,
        onlineNumber: 0,
        praiseNumber: 0,
        realPlayGameList: [],
        resVersion: 0,
        turntableStatus: 0,
        version: 0,
        visitorEnter: 0,
        warmUpResponse: {
            authorInfo: self.author,
            bannerPic: self.banner,
            featuredPlay: self.screenshot,
            gameCoverPic: self.pic,
            gameDetail: self.desc,
            gameId: gameId,
            gameTitle: self.name,
            images: self.banner,
            isPublish: 1
        }
    });
}

// GET /game/api/v1/games/app-engine/upgrade
async function getEngineUpgrade(request) {
    return responses.success({ downloadUrl: "", hash: "a", needUpgrade: false, resVersion: 0 });
}

// GET /game/api/:v/games/update/tip/info/app/:gameId
async function getUpdateTip(request) {
    return responses.success({ content: "", count: 0 });
}

// GET /game/api/v1/games/update/list/:userId
async function getUpdateList(request) {
    return responses.success(["", 0]);
}

// GET /user/api/:v/users/device/token
async function getDeviceToken(request) {
    return responses.success("dev");
}

// GET /game/api/v2/game/auth?typeId=<gameId>
// Self-contained (does not depend on services/game/service.js): issues the signed
// dispatch token, stores it in redis and points dispUrl at THIS api.
async function gameAuth(request) {
    const userId = request.getUserId();
    const gameId = request.query.typeId;
    const servers = readJson(SERVERS_FILE, { games: {} });
    if (!servers.games[gameId]) {
        logger.warn(`GameAuth: game ${gameId} has no entry in config/gameservers.json`);
        return responses.gameNotExists();
    }

    const dispatchToken = webtoken.create({ gameId: gameId });
    const timestamp = Date.now();

    const gameAccount = await GameAccount.fromUserId(userId);
    gameAccount.setAccessToken(dispatchToken.dbToken);
    gameAccount.setTimestamp(timestamp);
    await gameAccount.save();

    const signature = crypto.createHash("sha1")
                            .update(authConfig.gameSecretKey + userId + timestamp)
                            .digest("hex");

    return responses.success({
        token: dispatchToken.userToken,
        signature: signature,
        timestamp: timestamp,
        region: 1001,
        dispUrl: baseUrl(request)
    });
}

// Works out which game the client wants from the dispatch token.
// - signed token issued by gameAuth (salt.payload.signature), checked against redis
// - or a plain game id such as "g1001" (game-srx style)
async function resolveGameId(userId, token) {
    if (!token) return null;
    if (/^g\d+(_\d+)?$/.test(token)) return token;

    const gameAccount = await GameAccount.fromUserId(userId);
    const check = webtoken.verify(token, gameAccount.getAccessToken());
    if (!check.isValid) {
        logger.warn(`Dispatch: invalid token for user ${userId}: ${check.err}`);
        return null;
    }

    try {
        return JSON.parse(Buffer.from(check.payload, "base64").toString("utf8")).gameId;
    } catch (e) {
        return null;
    }
}

// POST /v1/dispatch  (headers: x-shahe-uid, x-shahe-token)
// Tells the client which GameServer (ip:port) to join and which map to download.
async function dispatch(request) {
    const userId = request.headers["x-shahe-uid"];
    const token = request.headers["x-shahe-token"];

    const gameId = await resolveGameId(userId, token);
    if (!gameId) return responses.dispatchAuthFailed();

    const servers = readJson(SERVERS_FILE, { games: {} });
    const game = servers.games[gameId];
    if (!game) {
        logger.warn(`Dispatch: game ${gameId} has no entry in config/gameservers.json`);
        return responses.gameNotExists();
    }

    const host = hostOf(request);
    const address = host.replace(/:\d+$/, "");                // GameServer runs on the same device/IP
    if (!fs.existsSync(path.join(MAPS_DIR, `${game.map}.zip`))) {
        logger.warn(`Dispatch: map archive is missing: static/files/games/map/${game.map}.zip`);
    }

    const data = {
        gaddr: `${address}:${game.port}`,
        type: gameId,
        mid: game.map,
        mname: game.map,
        downurl: `http://${host}/static/files/games/map/${game.map}.zip`,
        name: "",
        signature: servers.signature,
        timestamp: servers.timestamp,
        userId: userId
    };
    logger.info(`Dispatch: user ${userId} -> ${gameId} at ${data.gaddr} (map ${game.map})`);
    return responses.success(data);
}


// ---------------------------------------------------------------------
// Harmless stub endpoints that answer "success". The client shows
// "Unknown code:500" if one of these is missing while a game is starting.
// ---------------------------------------------------------------------
async function okEmpty(request) {
    return responses.success(null);
}

async function okObject(request) {
    return responses.success({});
}

async function okList(request) {
    return responses.success([]);
}

async function okPage(request) {
    return responses.success(pagedList([]));
}

// GET /game/api/v1/games/resource/version
async function getResourceVersion(request) {
    return responses.success({ downloadUrl: "", hash: "a", needUpgrade: false, resVersion: 0 });
}

// GET /game/api/v1/games/announcement/info and /stop/announcement/info
function noticeHandler(type) {
    return async function (request) {
        try {
            const database = require("@common/database");
            const notice = database.getKey(constants.DB_NOTICES_TABLE, type);
            return responses.success(notice ?? null);
        } catch (e) {
            return responses.success(null);
        }
    };
}
const getAnnouncement = noticeHandler("announcement");
const getStopAnnouncement = noticeHandler("maintenance");

// /shop/api/:v/shop/game/props - GET lists props (empty), PUT stays with the shop module
async function shopPropsGet(request) {
    return responses.success([]);
}

async function shopPropsPut(request) {
    const endpoints = require("@shop-service/controller");
    const ep = endpoints.find((e) => e.path === "/shop/api/:version/shop/game/props");
    if (!ep) return responses.success(null);
    return await ep.functions[ep.methods.indexOf("PUT")](request);
}

module.exports = {
    getAnnouncement, getStopAnnouncement, shopPropsGet, shopPropsPut,
    okEmpty, okObject, okList, okPage, getResourceVersion,
    getAllGames, getGamesByType, getRecommendation, getUgcGames, getGameDetails,
    getEngineUpgrade, getUpdateTip, getUpdateList, getDeviceToken, gameAuth, dispatch
};
