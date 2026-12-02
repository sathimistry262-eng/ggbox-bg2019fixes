// gamelist module: game lists, game pages, game auth and dispatch.
// Order matters: /games/recommendation must stay before /games/:gameId.
const service = require("@gamelist-service/service");

async function getAllGames(request) { return await service.getAllGames(request); }
async function getGamesByType(request) { return await service.getGamesByType(request); }
async function getRecommendation(request) { return await service.getRecommendation(request); }
async function getUgcGames(request) { return await service.getUgcGames(request); }
async function getGameDetails(request) { return await service.getGameDetails(request); }
async function getEngineUpgrade(request) { return await service.getEngineUpgrade(request); }
async function getUpdateTip(request) { return await service.getUpdateTip(request); }
async function getUpdateList(request) { return await service.getUpdateList(request); }
async function getDeviceToken(request) { return await service.getDeviceToken(request); }
async function gameAuth(request) { return await service.gameAuth(request); }
async function dispatch(request) { return await service.dispatch(request); }
async function getAnnouncement(request) { return await service.getAnnouncement(request); }
async function getStopAnnouncement(request) { return await service.getStopAnnouncement(request); }
async function shopPropsGet(request) { return await service.shopPropsGet(request); }
async function shopPropsPut(request) { return await service.shopPropsPut(request); }
async function okEmpty(request) { return await service.okEmpty(request); }
async function okObject(request) { return await service.okObject(request); }
async function okList(request) { return await service.okList(request); }
async function okPage(request) { return await service.okPage(request); }
async function getResourceVersion(request) { return await service.getResourceVersion(request); }

module.exports = [
    { "path": "/game/api/v1/games",                              "methods": ["GET"],  "functions": [getAllGames] },
    { "path": "/game/api/:v/games/recommendation/type",          "methods": ["GET"],  "functions": [getGamesByType] },
    { "path": "/game/api/v2/games/recommendation",               "methods": ["GET"],  "functions": [getRecommendation] },
    { "path": "/game/api/v1/games/ugc",                          "methods": ["GET"],  "functions": [getUgcGames] },
    { "path": "/game/api/v1/games/app-engine/upgrade",           "methods": ["GET"],  "functions": [getEngineUpgrade] },
    { "path": "/game/api/v1/games/update/list/:userId",          "methods": ["GET"],  "functions": [getUpdateList] },
    { "path": "/game/api/:v/games/update/tip/info/app/:gameId",  "methods": ["GET"],  "functions": [getUpdateTip] },
    { "path": "/game/api/v2/games/:gameId",                      "methods": ["GET"],  "functions": [getGameDetails] },
    { "path": "/game/api/v2/game/auth",                          "methods": ["GET"],  "functions": [gameAuth] },
    { "path": "/user/api/:v/users/device/token",                 "methods": ["GET"],  "functions": [getDeviceToken] },
    { "path": "/v1/dispatch",                                    "methods": ["POST"], "functions": [dispatch] },

    { "path": "/game/api/v1/games/announcement/info",            "methods": ["GET"],  "functions": [getAnnouncement] },
    { "path": "/game/api/v1/games/stop/announcement/info",       "methods": ["GET"],  "functions": [getStopAnnouncement] },
    { "path": "/game/api/v1/games/playlist/recently",            "methods": ["GET"],  "functions": [okList] },
    { "path": "/shop/api/:v/shop/game/props",                    "methods": ["GET", "PUT"], "functions": [shopPropsGet, shopPropsPut] },

    // ---- stubs that answer "success" instead of HTTP 500 ----
    { "path": "/game/api/v1/games/resource/version",             "methods": ["GET"],  "functions": [getResourceVersion] },
    { "path": "/game/api/v1/games/engine",                       "methods": ["PUT"],  "functions": [okEmpty] },
    { "path": "/game/api/v1/game/chat/room",                     "methods": ["POST", "DELETE"], "functions": [okObject, okEmpty] },
    { "path": "/game/api/v1/party/auth",                         "methods": ["GET"],  "functions": [okObject] },
    { "path": "/game/api/v1/games/playlist/friends",             "methods": ["GET"],  "functions": [okList] },
    { "path": "/game/api/v1/games/ugc/status",                   "methods": ["GET"],  "functions": [okObject] },
    { "path": "/game/api/v1/games/config/app/:gameId",           "methods": ["GET"],  "functions": [okObject] },
    { "path": "/game/api/v1/games/team/member/:teamId",          "methods": ["GET"],  "functions": [okList] },
    { "path": "/game/api/v1/games/:gameId/rank",                 "methods": ["GET"],  "functions": [okPage] },
    { "path": "/game/api/v1/games/:gameId/uses/rank",            "methods": ["GET"],  "functions": [okObject] },
    { "path": "/game/api/v1/games/:gameId/appreciation",         "methods": ["PUT"],  "functions": [okEmpty] },
    { "path": "/game/api/v1/game/:gameId/turntable",             "methods": ["GET", "PUT"], "functions": [okObject, okObject] }
];
