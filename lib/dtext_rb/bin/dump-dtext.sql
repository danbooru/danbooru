-- Dumps all the DText on the site as one JSON object per line. See "Dumping the site's DText" in README.md.
--
-- This uses the CSV format because the text format would escape the backslashes in the JSON. The quote and delimiter are
-- control characters because those never appear in JSON, so nothing gets quoted.
COPY (SELECT row_to_json(row) FROM (
  SELECT 'artist_commentary.original_title' AS source, id::bigint AS id, original_title::text AS dtext FROM artist_commentaries WHERE original_title <> ''
  UNION ALL
  SELECT 'artist_commentary.translated_title' AS source, id::bigint AS id, translated_title::text AS dtext FROM artist_commentaries WHERE translated_title <> ''
  UNION ALL
  SELECT 'artist_commentary.original_description' AS source, id::bigint AS id, original_description::text AS dtext FROM artist_commentaries WHERE original_description <> ''
  UNION ALL
  SELECT 'artist_commentary.translated_description' AS source, id::bigint AS id, translated_description::text AS dtext FROM artist_commentaries WHERE translated_description <> ''
  UNION ALL
  SELECT 'artist_commentary_version.original_title' AS source, id::bigint AS id, original_title::text AS dtext FROM artist_commentary_versions WHERE original_title <> ''
  UNION ALL
  SELECT 'artist_commentary_version.translated_title' AS source, id::bigint AS id, translated_title::text AS dtext FROM artist_commentary_versions WHERE translated_title <> ''
  UNION ALL
  SELECT 'artist_commentary_version.original_description' AS source, id::bigint AS id, original_description::text AS dtext FROM artist_commentary_versions WHERE original_description <> ''
  UNION ALL
  SELECT 'artist_commentary_version.translated_description' AS source, id::bigint AS id, translated_description::text AS dtext FROM artist_commentary_versions WHERE translated_description <> ''
  UNION ALL
  SELECT 'ban.reason' AS source, id::bigint AS id, reason::text AS dtext FROM bans WHERE reason <> ''
  UNION ALL
  SELECT 'comment.body' AS source, id::bigint AS id, body::text AS dtext FROM comments WHERE body <> ''
  UNION ALL
  SELECT 'dmail.body' AS source, id::bigint AS id, body::text AS dtext FROM dmails WHERE body <> ''
  UNION ALL
  SELECT 'forum_post.body' AS source, id::bigint AS id, body::text AS dtext FROM forum_posts WHERE body <> ''
  UNION ALL
  SELECT 'ip_ban.reason' AS source, id::bigint AS id, reason::text AS dtext FROM ip_bans WHERE reason <> ''
  UNION ALL
  SELECT 'mod_action.description' AS source, id::bigint AS id, description::text AS dtext FROM mod_actions WHERE description <> ''
  UNION ALL
  SELECT 'moderation_report.reason' AS source, id::bigint AS id, reason::text AS dtext FROM moderation_reports WHERE reason <> ''
  UNION ALL
  SELECT 'news_update.message' AS source, id::bigint AS id, message::text AS dtext FROM news_updates WHERE message <> ''
  UNION ALL
  SELECT 'pool.description' AS source, id::bigint AS id, description::text AS dtext FROM pools WHERE description <> ''
  UNION ALL
  SELECT 'pool_version.description' AS source, id::bigint AS id, description::text AS dtext FROM pool_versions WHERE description <> ''
  UNION ALL
  SELECT 'post_appeal.reason' AS source, id::bigint AS id, reason::text AS dtext FROM post_appeals WHERE reason <> ''
  UNION ALL
  SELECT 'post_disapproval.message' AS source, id::bigint AS id, message::text AS dtext FROM post_disapprovals WHERE message <> ''
  UNION ALL
  SELECT 'post_flag.reason' AS source, id::bigint AS id, reason::text AS dtext FROM post_flags WHERE reason <> ''
  UNION ALL
  SELECT 'tag_alias.reason' AS source, id::bigint AS id, reason::text AS dtext FROM tag_aliases WHERE reason <> ''
  UNION ALL
  SELECT 'tag_implication.reason' AS source, id::bigint AS id, reason::text AS dtext FROM tag_implications WHERE reason <> ''
  UNION ALL
  SELECT 'user_feedback.body' AS source, id::bigint AS id, body::text AS dtext FROM user_feedback WHERE body <> ''
  UNION ALL
  SELECT 'wiki_page.body' AS source, id::bigint AS id, body::text AS dtext FROM wiki_pages WHERE body <> ''
  UNION ALL
  SELECT 'wiki_page_version.body' AS source, id::bigint AS id, body::text AS dtext FROM wiki_page_versions WHERE body <> ''
) AS row) TO STDOUT (FORMAT csv, QUOTE E'\x01', DELIMITER E'\x02');
