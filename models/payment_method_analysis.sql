-- Payment Method Analysis by Customer
-- Analyzes customer payment preferences and diversity

with orders as (
    select * from {{ ref('orders') }}
),

payment_totals as (
    select
        customer_id,

        -- Total amounts by payment method
        sum(credit_card_amount) as total_credit_card,
        sum(coupon_amount) as total_coupon,
        sum(bank_transfer_amount) as total_bank_transfer,
        sum(gift_card_amount) as total_gift_card,
        sum(amount) as total_spent,

        -- Count distinct payment methods used
        (case when sum(credit_card_amount) > 0 then 1 else 0 end +
         case when sum(coupon_amount) > 0 then 1 else 0 end +
         case when sum(bank_transfer_amount) > 0 then 1 else 0 end +
         case when sum(gift_card_amount) > 0 then 1 else 0 end) as payment_method_diversity

    from orders
    group by customer_id
),

payment_percentages as (
    select
        customer_id,
        total_spent,
        payment_method_diversity,

        -- Calculate percentage of spending by method
        round(100.0 * total_credit_card / nullif(total_spent, 0), 2) as credit_card_pct,
        round(100.0 * total_coupon / nullif(total_spent, 0), 2) as coupon_pct,
        round(100.0 * total_bank_transfer / nullif(total_spent, 0), 2) as bank_transfer_pct,
        round(100.0 * total_gift_card / nullif(total_spent, 0), 2) as gift_card_pct,

        -- Determine preferred payment method (highest percentage)
        case
            when total_credit_card >= greatest(total_coupon, total_bank_transfer, total_gift_card) then 'credit_card'
            when total_coupon >= greatest(total_credit_card, total_bank_transfer, total_gift_card) then 'coupon'
            when total_bank_transfer >= greatest(total_credit_card, total_coupon, total_gift_card) then 'bank_transfer'
            when total_gift_card >= greatest(total_credit_card, total_coupon, total_bank_transfer) then 'gift_card'
            else 'none'
        end as preferred_payment_method

    from payment_totals
),

final as (
    select
        customer_id,
        preferred_payment_method,
        payment_method_diversity,
        credit_card_pct,
        coupon_pct,
        bank_transfer_pct,
        gift_card_pct,

        -- Insights for marketing
        case
            when coupon_pct > 50 then 'Discount Seeker'
            when gift_card_pct > 30 then 'Gift Purchaser'
            when payment_method_diversity >= 3 then 'Payment Flexible'
            when credit_card_pct = 100 then 'Credit Card Loyal'
            else 'Standard'
        end as payment_behavior_segment

    from payment_percentages
)

select * from final
