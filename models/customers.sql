with customers as (

    select * from {{ ref('stg_customers') }}

),

orders as (

    select * from {{ ref('stg_orders') }}

),

payments as (

    select * from {{ ref('stg_payments') }}

),

customer_orders as (

        select
        customer_id,

        min(order_date) as first_order,
        max(order_date) as most_recent_order,
        count(order_id) as number_of_orders
    from orders

    group by customer_id

),

customer_payments as (

    select
        orders.customer_id,
        sum(amount)::bigint as total_amount

    from payments

    left join orders on
         payments.order_id = orders.order_id

    group by orders.customer_id

),

payment_preferences as (

    select
        orders.customer_id,
        -- Find most frequently used payment method
        mode() within group (order by payments.payment_method) as preferred_payment_method

    from payments
    left join orders on payments.order_id = orders.order_id

    group by orders.customer_id

),

return_history as (

    select
        customer_id,
        sum(case when status in ('return_pending', 'returned') then 1 else 0 end) > 0 as has_returns

    from orders

    group by customer_id

),

final as (

    select
        customers.customer_id,
        customers.first_name,
        customers.last_name,
        customer_orders.first_order,
        customer_orders.most_recent_order,
        customer_orders.number_of_orders,
        customer_payments.total_amount as customer_lifetime_value,

        -- New churn-related metrics
        datediff('day', customer_orders.most_recent_order, current_date) as days_since_last_order,

        case
            when customer_orders.number_of_orders = 1 then 'New'
            when datediff('day', customer_orders.most_recent_order, current_date) <= 30 then 'Active'
            when datediff('day', customer_orders.most_recent_order, current_date) between 31 and 90 then 'At Risk'
            else 'Churned'
        end as customer_status,

        payment_preferences.preferred_payment_method,
        coalesce(return_history.has_returns, false) as has_returns

    from customers

    left join customer_orders
        on customers.customer_id = customer_orders.customer_id

    left join customer_payments
        on  customers.customer_id = customer_payments.customer_id

    left join payment_preferences
        on customers.customer_id = payment_preferences.customer_id

    left join return_history
        on customers.customer_id = return_history.customer_id

)

select * from final
