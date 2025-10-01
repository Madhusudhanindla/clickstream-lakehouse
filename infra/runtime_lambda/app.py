import os, json, base64, time, uuid
import boto3

fh = boto3.client("firehose")
STREAM = os.environ["FIREHOSE_STREAM"]

REQUIRED = {"event_time","user_id","event_name"}
ALLOWED  = REQUIRED | {"page","device","utm_source","utm_campaign","session_id","props"}

def handler(event, context):
    try:
        body = event.get("body", "")
        if event.get("isBase64Encoded"):
            body = base64.b64decode(body).decode("utf-8")
        data = json.loads(body)
        records = data if isinstance(data, list) else [data]
        out = []
        ts = int(time.time()*1000)
        for r in records:
            if not REQUIRED.issubset(r.keys()):
                continue
            clean = {k: r[k] for k in r.keys() if k in ALLOWED}
            clean["received_ts"] = ts
            clean.setdefault("session_id", str(uuid.uuid4()))
            out.append({"Data": (json.dumps(clean) + "\n").encode("utf-8")})
        for i in range(0, len(out), 400):
            fh.put_record_batch(DeliveryStreamName=STREAM, Records=out[i:i+400])
        return {"statusCode": 200, "body": json.dumps({"ok": True, "ingested": len(out)})}
    except Exception as e:
        return {"statusCode": 500, "body": json.dumps({"ok": False, "error": str(e)})}
