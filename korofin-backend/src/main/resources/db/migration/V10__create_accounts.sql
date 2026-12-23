-- Dominio account (fase 2 de docs/plan-evolucion.md): cuentas (efectivo, banco, tarjeta débito,
-- ahorro) y su libro de movimientos, más el enlace opcional de gastos e ingresos a un asiento.
-- Migración aditiva: crea tablas nuevas y agrega columnas NULL a expenses/incomes, sin tocar
-- ninguna fila existente.

-- ---------------------------------------------------------------------------------------------
-- Cuentas
-- ---------------------------------------------------------------------------------------------

CREATE TABLE accounts (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id             BIGINT NOT NULL,
    name                VARCHAR(100) NOT NULL,
    type                VARCHAR(20) NOT NULL,
    bank                VARCHAR(100),
    last_four           VARCHAR(4),
    -- Suma cacheada del libro account_movements; solo cambia por los UPDATE atómicos de
    -- AccountRepository (ver su Javadoc), nunca sobrescribiéndolo desde la aplicación.
    current_balance     NUMERIC(15, 2) NOT NULL DEFAULT 0,
    -- Meta de ahorro (solo SAVINGS).
    target_amount       NUMERIC(15, 2),
    target_date         DATE,
    archived            BOOLEAN NOT NULL DEFAULT FALSE,
    created_at          TIMESTAMPTZ NOT NULL,
    updated_at          TIMESTAMPTZ,
    -- ON DELETE CASCADE: una cuenta no tiene sentido sin su usuario dueño.
    CONSTRAINT fk_accounts_user FOREIGN KEY (user_id)
        REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT chk_accounts_type CHECK (type IN ('CASH', 'BANK', 'DEBIT_CARD', 'SAVINGS')),
    -- Red de seguridad: la defensa principal contra retiros que superen el saldo es el UPDATE
    -- atómico condicional AccountRepository#decrementBalance.
    CONSTRAINT chk_accounts_balance_non_negative CHECK (current_balance >= 0),
    CONSTRAINT chk_accounts_target_amount_positive CHECK (target_amount IS NULL OR target_amount > 0),
    CONSTRAINT chk_accounts_target_only_savings
        CHECK (type = 'SAVINGS' OR (target_amount IS NULL AND target_date IS NULL)),
    CONSTRAINT chk_accounts_last_four CHECK (last_four IS NULL OR last_four ~ '^[0-9]{4}$')
);

CREATE INDEX idx_accounts_user_id ON accounts (user_id);

-- ---------------------------------------------------------------------------------------------
-- Libro de movimientos (inmutable: sin UPDATE ni DELETE desde la aplicación)
-- ---------------------------------------------------------------------------------------------

CREATE TABLE account_movements (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    account_id          BIGINT NOT NULL,
    type                VARCHAR(20) NOT NULL,
    -- Siempre positivo: el efecto sobre el saldo lo determina "type", no el signo del monto.
    amount              NUMERIC(15, 2) NOT NULL,
    -- "movement_date" y no "date", por la misma convención que card_movements.
    movement_date       DATE NOT NULL,
    description         VARCHAR(255),
    -- Une las dos patas (TRANSFER_OUT / TRANSFER_IN) de un traspaso; NULL en el resto de tipos.
    transfer_id         UUID,
    created_at          TIMESTAMPTZ NOT NULL,
    -- ON DELETE CASCADE: un asiento no tiene sentido sin su cuenta.
    CONSTRAINT fk_account_movements_account FOREIGN KEY (account_id)
        REFERENCES accounts (id) ON DELETE CASCADE,
    CONSTRAINT chk_account_movements_type CHECK (type IN
        ('DEPOSIT', 'WITHDRAWAL', 'TRANSFER_IN', 'TRANSFER_OUT', 'ADJUSTMENT_IN', 'ADJUSTMENT_OUT')),
    CONSTRAINT chk_account_movements_amount_positive CHECK (amount > 0)
);

CREATE INDEX idx_account_movements_account_date ON account_movements (account_id, movement_date);
CREATE INDEX idx_account_movements_transfer_id ON account_movements (transfer_id)
    WHERE transfer_id IS NOT NULL;

-- ---------------------------------------------------------------------------------------------
-- FKs de expenses e incomes hacia el asiento de cuenta (mismo patrón que V3)
-- ---------------------------------------------------------------------------------------------

ALTER TABLE expenses ADD COLUMN account_movement_id BIGINT;
ALTER TABLE incomes ADD COLUMN account_movement_id BIGINT;

-- ON DELETE SET NULL: borrar el asiento no debe borrar el historial del gasto o ingreso; solo
-- pierde el vínculo.
ALTER TABLE expenses ADD CONSTRAINT fk_expenses_account_movement
    FOREIGN KEY (account_movement_id) REFERENCES account_movements (id) ON DELETE SET NULL;
ALTER TABLE incomes ADD CONSTRAINT fk_incomes_account_movement
    FOREIGN KEY (account_movement_id) REFERENCES account_movements (id) ON DELETE SET NULL;

CREATE INDEX idx_expenses_account_movement_id ON expenses (account_movement_id);
CREATE INDEX idx_incomes_account_movement_id ON incomes (account_movement_id);
