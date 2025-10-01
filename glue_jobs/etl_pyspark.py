import sys, os
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F, types as T

args = getResolvedOptions(sys.argv, ["JOB_NAME","RAW_BUCKET","LAKE_BUCKET","DB"])
RAW  = f"s3://{args['RAW_BUCKET']}/demo/json/"
LAKE = f"s3://{args['LAKE_BUCKET']}"
DB   = args["DB"]

sc = SparkContext()
glue = GlueContext(sc)
spark = glue.spark_session

df = spark.read.json(RAW)
df = (df.withColumn("event_time", F.to_timestamp("ts"))
        .withColumn("dt", F.to_date("event_time"))
        .select(
            F.col("user_id").cast(T.StringType()),
            F.col("event_name").cast(T.StringType()),
            F.col("page").cast(T.StringType()),
            "event_time","dt"))

(df.write.mode("overwrite")
   .partitionBy("dt")
   .parquet(f"{LAKE}/silver/events/"))

spark.sql(f"CREATE DATABASE IF NOT EXISTS {DB}")
spark.sql(f"""
CREATE EXTERNAL TABLE IF NOT EXISTS {DB}.events_silver (
  user_id string,
  event_name string,
  page string,
  event_time timestamp
)
PARTITIONED BY (dt date)
STORED AS PARQUET
LOCATION '{LAKE}/silver/events/'
""")
spark.sql(f"MSCK REPAIR TABLE {DB}.events_silver")

job = Job(glue)
job.init(args["JOB_NAME"], args)
job.commit()
