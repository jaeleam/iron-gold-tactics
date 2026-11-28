#!/bin/bash
# usage: tripo1.sh name  -> uploads name.png, starts an H3.1 single-image build; writes tripo/task_name.json
K=$(cat ~/.secrets/tripo_key); n=$1
for try in 1 2 3; do curl -sS -H "Authorization: Bearer $K" -F "file=@$n.png" https://api.tripo3d.ai/v2/openapi/upload > tripo/up_$n.json; tok=$(python3 -c "import json;print(json.load(open('tripo/up_$n.json'))['data']['image_token'])" 2>/dev/null) && break; sleep 3; done
python3 -c "
import json;print(json.dumps({'type':'image_to_model','file':{'type':'png','file_token':'$tok'},'model_version':'v3.1-20260211','texture':True,'pbr':True,'texture_quality':'detailed','face_limit':12000}))" > tripo/payload_$n.json
curl -sS -H "Authorization: Bearer $K" -H "Content-Type: application/json" -d @tripo/payload_$n.json https://api.tripo3d.ai/v2/openapi/task > tripo/task_$n.json; cat tripo/task_$n.json; echo
