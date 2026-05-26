-- ============================================================
-- Megatron-LM SPCS: Monitor Training Jobs
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE DATABASE MEGATRON_DB;
USE SCHEMA TRAINING;

-- 1. Check compute pool status
DESCRIBE COMPUTE POOL MEGATRON_GPU_POOL;

-- 2. List all services/jobs
SHOW SERVICES IN SCHEMA MEGATRON_DB.TRAINING;

-- 3. Check preprocessing job status
DESCRIBE SERVICE MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;

-- 4. Check training job status
DESCRIBE SERVICE MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;

-- 5. View preprocessing logs
SELECT SYSTEM$GET_SERVICE_LOGS(
  'MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB', '0', 'megatron-preprocess', 100
);

-- 6. View training logs (loss, iteration, throughput)
SELECT SYSTEM$GET_SERVICE_LOGS(
  'MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB', '0', 'megatron-training', 100
);

-- 7. Check saved checkpoints
LIST @CHECKPOINT_STAGE;

-- 8. Check processed data files
LIST @PROCESSED_DATA_STAGE;

-- 9. Check job history (last 30 days)
SELECT *
FROM TABLE(MEGATRON_DB.INFORMATION_SCHEMA.SPCS_GET_LOGS(
  'MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB'
))
ORDER BY TIMESTAMP DESC
LIMIT 50;

-- 10. Cleanup (uncomment to run)
-- DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;
-- DROP SERVICE IF EXISTS MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB;
-- ALTER COMPUTE POOL MEGATRON_GPU_POOL SUSPEND;
