from datetime import datetime, timedelta
from airflow import DAG
from airflow.providers.amazon.aws.operators.glue import GlueJobOperator
from airflow.providers.amazon.aws.operators.athena import AthenaOperator

AWS_REGION = "us-east-1"
GLUE_JOB   = "clickstream-etl"
DB         = "demo_db"
WG         = "madhu-clickstream_wg"  # or "primary"

default_args = {"owner":"you","retries":1,"retry_delay":timedelta(minutes=5)}

with DAG(
    dag_id="clickstream_hourly",
    start_date=datetime(2025,9,25),
    schedule="@hourly",
    catchup=False,
    default_args=default_args,
) as dag:

    run_glue = GlueJobOperator(
        task_id="run_glue_etl",
        job_name=GLUE_JOB,
        script_args={
            "--RAW_BUCKET": "madhu-clickstream-lake",
            "--LAKE_BUCKET":"madhu-clickstream-lake",
            "--DB": DB,
        },
        region_name=AWS_REGION,
        wait_for_completion=True,
        verbose=True,
    )

    sanity = AthenaOperator(
        task_id="sanity_check",
        query=f"""
            SELECT dt, event_name, count(*) AS n
            FROM {DB}.events_silver
            WHERE dt >= date_add('day', -1, current_date)
            GROUP BY 1,2 ORDER BY 1 DESC, 2;
        """,
        database=DB,
        output_location=f"s3://madhu-clickstream-lake/athena-results/",
        workgroup=WG,
    )

    run_glue >> sanity
