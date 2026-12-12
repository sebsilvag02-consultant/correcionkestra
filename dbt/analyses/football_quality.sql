with fixture_dates as (
    select 'appearance' as asset, a.date as source_date, g.date as game_date,
           g.game_id is null as orphan
    from {{ ref('appearances') }} a
    left join {{ ref('games') }} g on a.game_id = g.game_id
    union all
    select 'event', e.date, g.date, g.game_id is null
    from {{ ref('game_events') }} e
    left join {{ ref('games') }} g on e.game_id = g.game_id
    union all
    select 'lineup', l.date, g.date, g.game_id is null
    from {{ ref('game_lineups') }} l
    left join {{ ref('games') }} g on l.game_id = g.game_id
), checks as (
    select 'completitud' as dimension, 'club sin valor de mercado' as check_name,
           count_if(total_market_value is null) as affected, count(*) as denominator
    from {{ ref('clubs') }}
    union all
    select 'completitud', 'fecha de nacimiento ausente', count_if(date_of_birth is null), count(*)
    from {{ ref('players') }}
    union all
    select 'completitud', 'fee desconocido', count_if(transfer_fee is null), count(*)
    from {{ ref('transfers') }}
    union all
    select 'precision', 'victoria distinta del marcador',
           count_if(is_win <> (own_goals > opponent_goals)), count(*)
    from {{ ref('club_games') }}
    where is_win is not null and own_goals is not null and opponent_goals is not null
    union all
    select 'consistencia', asset || ' sin partido de referencia', count_if(orphan), count(*)
    from fixture_dates group by asset
    union all
    select 'consistencia', asset || ' con fecha distinta del partido',
           count_if(source_date <> game_date), count(*)
    from fixture_dates where source_date is not null and game_date is not null
    group by asset
    union all
    select 'consistencia', 'partido Gold con competicion fuera de dimension',
           count_if(c.competition_id is null), count(*)
    from {{ ref('fact_player_match') }} m
    left join {{ ref('dim_competition') }} c on m.competition_id = c.competition_id
    where m.competition_id is not null
    union all
    select 'validez', 'evento con minuto centinela', count_if(minute = -1), count(*)
    from {{ ref('game_events') }}
    union all
    select 'validez', 'valoracion Gold igual a cero', count_if(market_value_in_eur = 0), count(*)
    from {{ ref('fact_player_valuation') }}
    union all
    select 'validez', 'jugador con altura fuera de 140 a 220 cm',
           count_if(height_in_cm not between 140 and 220), count(*)
    from {{ ref('dim_player') }} where height_in_cm is not null
)
select dimension, check_name, coalesce(affected, 0) as affected, denominator
from checks
order by dimension, check_name
