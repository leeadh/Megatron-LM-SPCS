-- ============================================================
-- Megatron-LM SPCS: Upload Data & Vocab Files
-- ============================================================
-- Upload sample training data, GPT-2 tokenizer files, and
-- SPCS spec files to Snowflake stages.
--
-- PREREQUISITE: Run from CLI first:
--   snow stage copy data/sample_data.jsonl @MEGATRON_DB.TRAINING.RAW_DATA_STAGE
--   snow stage copy specs/preprocess_spec.yaml @MEGATRON_DB.TRAINING.SPECS_STAGE
--   snow stage copy specs/training_spec.yaml @MEGATRON_DB.TRAINING.SPECS_STAGE
--
-- Or use PUT commands below (from SnowSQL / worksheet):
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE DATABASE MEGATRON_DB;
USE SCHEMA TRAINING;

-- Upload sample data
PUT file:///Users/adlee/Documents/github/Megatron-LM-SPCS/data/sample_data.jsonl
  @RAW_DATA_STAGE
  AUTO_COMPRESS = FALSE
  OVERWRITE = TRUE;

-- Upload spec files
PUT file:///Users/adlee/Documents/github/Megatron-LM-SPCS/specs/preprocess_spec.yaml
  @SPECS_STAGE
  AUTO_COMPRESS = FALSE
  OVERWRITE = TRUE;

PUT file:///Users/adlee/Documents/github/Megatron-LM-SPCS/specs/training_spec.yaml
  @SPECS_STAGE
  AUTO_COMPRESS = FALSE
  OVERWRITE = TRUE;

PUT file:///Users/adlee/Documents/github/Megatron-LM-SPCS/specs/training_spec_a100.yaml
  @SPECS_STAGE
  AUTO_COMPRESS = FALSE
  OVERWRITE = TRUE;

-- Download GPT-2 vocab and merges files
-- These need to be downloaded locally first, then uploaded:
--   curl -o /tmp/gpt2-vocab.json https://s3.amazonaws.com/models.huggingface.co/bert/gpt2-vocab.json
--   curl -o /tmp/gpt2-merges.txt https://s3.amazonaws.com/models.huggingface.co/bert/gpt2-merges.txt
--
-- Then upload:
-- PUT file:///tmp/gpt2-vocab.json @VOCAB_STAGE AUTO_COMPRESS = FALSE OVERWRITE = TRUE;
-- PUT file:///tmp/gpt2-merges.txt @VOCAB_STAGE AUTO_COMPRESS = FALSE OVERWRITE = TRUE;

-- Verify uploads
LIST @RAW_DATA_STAGE;
LIST @VOCAB_STAGE;
LIST @SPECS_STAGE;
