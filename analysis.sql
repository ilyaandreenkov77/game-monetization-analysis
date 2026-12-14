-- Часть 1. Исследовательский анализ данных
-- Задача 1. Исследование доли платящих игроков

-- 1.1. Доля платящих пользователей по всем данным:
SELECT
    COUNT(id) AS total_users,
    SUM(payer) AS paying_users,
    ROUND(SUM(payer) * 1.0 / COUNT(id), 2) AS paying_ratio_percent
FROM fantasy.users;

-- 1.2. Доля платящих пользователей в разрезе расы персонажа:

SELECT
    r.race,
    SUM(u.payer) AS count_paying_race,
    COUNT(u.id) AS count_race,
    ROUND(AVG(u.payer), 4) AS paying_ratio_percent  -- Вместо SUM и деления
FROM fantasy.users AS u
LEFT JOIN fantasy.race AS r ON u.race_id = r.race_id
GROUP BY r.race
ORDER BY paying_ratio_percent DESC;

-- Задача 2. Исследование внутриигровых покупок
-- 2.1. Статистические показатели по полю amount:
SELECT
    COUNT(e.transaction_id) AS total_events,
    SUM(e.amount) AS total_cost,
    MIN(e.amount) AS min_cost,
    MAX(e.amount) AS max_cost,
    AVG(e.amount) AS avg_cost,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY e.amount) AS median_cost,
    STDDEV(e.amount) AS stddev_cost
FROM fantasy.events e
WHERE amount <> 0;
-- 2.2: Аномальные нулевые покупки:
WITH zero_count AS (
    SELECT
        COUNT(*) AS total_event,
        --(SELECT COUNT(*) FROM fantasy.events WHERE amount = 0) AS zero_cost
        COUNT(CASE WHEN amount = 0 THEN 1 END) AS zero_cost
    FROM fantasy.events
)
SELECT
    total_event,
    zero_cost,
    (zero_cost * 1.0 / total_event) AS ratio_zero_cost_percent
FROM zero_count;
-- 2.3: Популярные эпические предметы:

SELECT
    i.game_items,
    COUNT(*) AS absolute_sales,
    ROUND(COUNT(*) * 1.0 / SUM(COUNT(*)) OVER(), 3) AS relative_sales_percent,
    ROUND(COUNT(DISTINCT e.id) * 1.0 / (SELECT COUNT(DISTINCT id) FROM fantasy.events WHERE amount <> 0), 2) AS ratio_users_percent
FROM fantasy.events e
LEFT JOIN fantasy.items i ON e.item_code = i.item_code
WHERE e.amount <> 0
GROUP BY i.game_items
ORDER BY absolute_sales DESC;

-- Часть 2. Решение ad hoc-задачи
WITH registered_players AS (
    SELECT
        r.race,
        COUNT(u.id) as total_players
    FROM fantasy.users u
    JOIN fantasy.race r ON u.race_id = r.race_id
    GROUP BY r.race
),
internal_purchases AS (
	SELECT
    r.race,
    COUNT(DISTINCT e.id) AS num_purchases,
    ROUND(
        COUNT(DISTINCT CASE WHEN u.payer = 1 THEN e.id END) * 1.0 /
        COUNT(DISTINCT e.id),
        4
    ) AS share_num_purchases
	FROM fantasy.users u
	LEFT JOIN fantasy.events e ON u.id = e.id
	LEFT JOIN fantasy.race r ON u.race_id = r.race_id
	WHERE e.amount > 0
	GROUP BY r.race
),
donations_race AS (SELECT
    r.race,
    COUNT(*) as paying_players_count
FROM fantasy.users u
LEFT JOIN fantasy.race r ON u.race_id = r.race_id
WHERE u.payer = 1
GROUP BY r.race
),
transactions_race AS (SELECT
    r.race,
    COUNT(DISTINCT e.id) AS players_with_internal_purchases
FROM fantasy.users u
LEFT JOIN fantasy.events e ON u.id = e.id
LEFT JOIN fantasy.race r ON u.race_id = r.race_id
WHERE e.id IS NOT NULL
GROUP BY r.race
),
inform_tabl AS (
	SELECT ip.race,
	ip.num_purchases,
	ip.share_num_purchases,
	dr.paying_players_count,
    tr.players_with_internal_purchases ,
    ROUND(
        (dr.paying_players_count * 1.0 / tr.players_with_internal_purchases ),
        3
    ) AS payer_share_among_purchasers
FROM internal_purchases ip
LEFT JOIN donations_race dr ON ip.race = dr.race
LEFT JOIN transactions_race tr ON ip.race = tr.race
),
purchase_stats AS (
    SELECT
        r.race,
        COUNT(DISTINCT e.id) AS players_with_purchases,  -- уникальные покупатели
        COUNT(*) AS total_purchases,                     -- всего покупок
        SUM(e.amount) AS total_amount,                   -- общая сумма покупок
        COUNT(DISTINCT CASE WHEN u.payer = 1 THEN e.id END) AS paying_players  -- платящие покупатели
    FROM fantasy.events e
    LEFT JOIN fantasy.users u ON e.id = u.id
    LEFT JOIN fantasy.race r ON u.race_id = r.race_id
    WHERE e.amount > 0
    GROUP BY r.race
),
purchase_metrics AS (
	SELECT
    race,
    ROUND(total_purchases * 1.0 / players_with_purchases, 3) AS avg_purchases_per_player,
    ROUND((total_amount * 1.0 / total_purchases)::numeric, 3) AS avg_purchase_value_per_player,
    ROUND((total_amount * 1.0 / players_with_purchases)::numeric, 3) AS avg_total_spent_per_player
    FROM purchase_stats
)
SELECT
    rp.race,
    rp.total_players,
    ip.num_purchases,
    ip.share_num_purchases,
    ROUND(
        (ip.num_purchases * 1.0 / rp.total_players)::numeric,
        3
    ) AS share_players_with_purchases,
    ROUND(
        (dr.paying_players_count * 1.0 / NULLIF(tr.players_with_internal_purchases, 0))::numeric,
        3
    ) AS payer_share_among_purchasers,
    pm.avg_purchases_per_player,
    pm.avg_purchase_value_per_player,
    pm.avg_total_spent_per_player
FROM registered_players rp
LEFT JOIN internal_purchases ip ON rp.race = ip.race
LEFT JOIN donations_race dr ON rp.race = dr.race
LEFT JOIN transactions_race tr ON rp.race = tr.race
LEFT JOIN purchase_metrics pm ON rp.race = pm.race;
