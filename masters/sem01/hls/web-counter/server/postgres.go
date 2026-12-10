package main

import (
	"database/sql"
	"fmt"

	_ "github.com/jackc/pgx/v5/stdlib"
)

type PostgresCounter struct {
	database *sql.DB
}

func NewPostgresCounter(database *sql.DB) *PostgresCounter {
	return &PostgresCounter{database: database}
}

func (counter *PostgresCounter) Inc() error {
	result, err := counter.database.Exec("UPDATE user_counter SET counter = counter + 1 WHERE user_id = 1;")
	if err != nil {
		return fmt.Errorf("failed to increment counter: %w", err)
	}

	affectedRows, err := result.RowsAffected()
	if err != nil {
		return fmt.Errorf("check affected rows: %w", err)
	}

	if affectedRows != 1 {
		return fmt.Errorf("expected to update 1 row, updated %d", affectedRows)
	}

	return nil
}

func (counter *PostgresCounter) Get() (int64, error) {
	var value int64

	err := counter.database.QueryRow(
		"SELECT counter FROM user_counter WHERE user_id = 1;",
	).Scan(&value)
	if err != nil {
		return 0, fmt.Errorf("failed to get counter: %w", err)
	}

	return value, nil
}

func (counter *PostgresCounter) Reset() error {

	result, err := counter.database.Exec(
		"UPDATE user_counter SET counter = 0, version = 0 WHERE user_id = 1;",
	)

	if err != nil {
		return fmt.Errorf("failed to reset counter: %w", err)
	}

	affectedRows, err := result.RowsAffected()
	if err != nil {
		return fmt.Errorf("check affected rows: %w", err)
	}

	if affectedRows != 1 {
		return fmt.Errorf("expected to update 1 row, updated %d", affectedRows)
	}

	return nil
}

var _ Counter = (*PostgresCounter)(nil)
