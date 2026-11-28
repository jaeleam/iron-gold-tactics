#!/bin/bash
# usage: mv31.sh name [extra-json] -> uploads name_{front,left,back,right}.png, starts an H3.1 multiview task
K=$(cat ~/.secrets/tripo_key); t=$1; extra=${2:-'{}'}; toks=()
# Tripo "left" is the figure's own left side: in <name>_left.png the figure faces the LEFT edge of the picture.
for v in front left back right; do
  for try in 1 2 3; do curl -sS -H "Authorization: Bearer $K" -F "file=@${t}_$v.png" https://api.tripo3d.ai/v2/openapi/upload > tripo/up_${t}_$v.json; tok=$(python3 -c "import json;print(json.load(open('tripo/up_${t}_$v.json'))['data']['image_token'])" 2>/dev/null) && break; sleep 3; done
  toks+=("$tok")
done
python3 - "$extra" "${toks[@]}" <<'P' > tripo/payload_$t.json
import json,sys
d={"type":"multiview_to_model","files":[{"type":"png","file_token":x} for x in sys.argv[2:]],"model_version":"v3.1-20260211","texture":True,"pbr":True,"texture_quality":"detailed","texture_alignment":"original_image","geometry_quality":"detailed","face_limit":30000}
d.update(json.loads(sys.argv[1])); print(json.dumps(d))
P
curl -sS -H "Authorization: Bearer $K" -H "Content-Type: application/json" -d @tripo/payload_$t.json https://api.tripo3d.ai/v2/openapi/task > tripo/task_$t.json; cat tripo/task_$t.json; echo
