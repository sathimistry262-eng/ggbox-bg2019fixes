#!/bin/bash
# Resolve the project-level static directory (<project>/static),
# even when this script lives under <project>/source/ or source/server/.
_SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
PROJECT_ROOT="$_SCRIPT_DIR"
while [ ! -d "$PROJECT_ROOT/static" ] && [ "$PROJECT_ROOT" != "/" ]; do
  PROJECT_ROOT="$(dirname "$PROJECT_ROOT")"
done
STATIC_DIR="$PROJECT_ROOT/static"
export PROJECT_ROOT STATIC_DIR
# Jail Break (g1014) - GameServer instance, port 19130, map m1014
cd "$(dirname "$0")"
mkdir -p logs

ARGS='{"ip":"127.0.0.1","port":19130,"logdir":"./logs","scriptdir":"./Script/g1001_g1030/JailBreak/src","testscriptdir":"./Script/g1001_g1030/JailBreak/src","scriptcommondir":"./Script/Common","testscriptcommondir":"./Script/Common","mapdir":"./map","id":"g1014","mapid":"g1014","name":"m1014","monitoraddr":"127.0.0.1:9900","maxplayer":16,"teamnum":4,"gtype":"","propAddr":"http://127.0.0.1:7980","rankAddr":"http://127.0.0.1:7980","rewardAddr":"http://127.0.0.1:7980","blockymodsUrl":"http://127.0.0.1:7980","blockymodsRewardAddr":"http://127.0.0.1:7980","blockmanUrl":"http://127.0.0.1:7980","isDebug":false,"userConf":"","secret":"","isChina":false,"heartbeatInterval":5,"dbconfig":{"addr":"","user":"","password":"","dbname":""},"redisConfig":{"ip":"","password":"","port":0},"gameDataServiceAddr":"http://127.0.0.1:8079","gameRankParams":""}'
export LD_LIBRARY_PATH=$PWD:$LD_LIBRARY_PATH

while true; do
    echo "Starting GameServer (Jail Break)..."
    ./GameServer "$ARGS"
    echo "GameServer exited. Restarting in 1 second..."
    sleep 1
done
