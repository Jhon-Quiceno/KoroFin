-- Presupuesto mensual por categoría de gasto (fase 5 de docs/plan-evolucion.md). Se repite cada mes;
-- lo gastado no se guarda: se calcula de expenses. Migración aditiva.
-- El dueño es el de la categoría, así que no se duplica user_id.
CREATE TABLE budgets (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_id     BIGINT NOT NULL,
    monthly_amount  NUMERIC(15, 2) NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL,
    updated_at      TIMESTAMPTZ NOT NULL,
    CONSTRAINT fk_budgets_category FOREIGN KEY (category_id)
        REFERENCES categories (id) ON DELETE CASCADE,
    CONSTRAINT uk_budgets_category UNIQUE (category_id),
    CONSTRAINT chk_budgets_monthly_amount_positive CHECK (monthly_amount > 0)
);
