-- Customer Churn Risk Scoring Model
-- Combines multiple factors to predict churn probability

with customers as (
    select * from {{ ref('customers') }}
),

order_patterns as (
    select * from {{ ref('customer_order_pattern') }}
),

churn_scoring as (
    select
        c.customer_id,
        c.customer_status,
        c.days_since_last_order,
        c.number_of_orders,
        c.customer_lifetime_value,
        c.has_returns,
        op.avg_days_between_orders,

        -- Recency Score (40% weight): Higher days since last order = higher risk
        case
            when c.days_since_last_order is null then 0
            when c.days_since_last_order > 120 then 40
            when c.days_since_last_order > 90 then 35
            when c.days_since_last_order > 60 then 25
            when c.days_since_last_order > 30 then 15
            else 0
        end as recency_risk_score,

        -- Frequency Score (30% weight): Declining order frequency = higher risk
        case
            when c.number_of_orders = 1 then 30  -- New customers are risky
            when c.number_of_orders between 2 and 3 then 20
            when c.number_of_orders between 4 and 6 then 10
            else 0
        end as frequency_risk_score,

        -- Return Behavior Score (20% weight): Returns indicate dissatisfaction
        case
            when c.has_returns then 20
            else 0
        end as return_risk_score,

        -- Value Score (10% weight): Low value customers are higher churn risk
        case
            when c.customer_lifetime_value < 1000 then 10
            when c.customer_lifetime_value < 2000 then 5
            else 0
        end as value_risk_score

    from customers c
    left join order_patterns op on c.customer_id = op.customer_id
),

risk_calculation as (
    select
        customer_id,
        customer_status,
        days_since_last_order,
        number_of_orders,
        customer_lifetime_value,
        has_returns,
        avg_days_between_orders,

        -- Total churn risk score (0-100)
        recency_risk_score + frequency_risk_score + return_risk_score + value_risk_score as churn_risk_score,

        -- Risk categorization
        case
            when (recency_risk_score + frequency_risk_score + return_risk_score + value_risk_score) >= 60 then 'Critical'
            when (recency_risk_score + frequency_risk_score + return_risk_score + value_risk_score) >= 40 then 'High'
            when (recency_risk_score + frequency_risk_score + return_risk_score + value_risk_score) >= 20 then 'Medium'
            else 'Low'
        end as risk_category

    from churn_scoring
),

final as (
    select
        customer_id,
        customer_status,
        days_since_last_order,
        number_of_orders,
        customer_lifetime_value,
        has_returns,
        avg_days_between_orders,
        churn_risk_score,
        risk_category,

        -- Reactivation priority (combines risk + value)
        row_number() over (
            order by
                case risk_category
                    when 'Critical' then 4
                    when 'High' then 3
                    when 'Medium' then 2
                    else 1
                end desc,
                customer_lifetime_value desc
        ) as reactivation_priority,

        -- Recommended action based on risk and value
        case
            when risk_category = 'Critical' and customer_lifetime_value > 3000 then 'Urgent: Personal outreach + VIP offer'
            when risk_category = 'Critical' then 'Urgent: Win-back campaign'
            when risk_category = 'High' and customer_lifetime_value > 2000 then 'High Priority: Exclusive discount'
            when risk_category = 'High' then 'Standard: Re-engagement email'
            when risk_category = 'Medium' then 'Monitor: Newsletter inclusion'
            else 'Low Priority: Standard marketing'
        end as recommended_action

    from risk_calculation
)

select * from final
