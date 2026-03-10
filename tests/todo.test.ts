import { describe, it, expect, beforeEach } from "vitest";
import { addTodo, listTodos, toggleTodo, removeTodo, resetTodos, searchTodos } from "../src/todo.js";

beforeEach(() => {
  resetTodos();
});

describe("addTodo", () => {
  it("should add a todo with incrementing id", () => {
    const t1 = addTodo("first");
    const t2 = addTodo("second");
    expect(t1.id).toBe(1);
    expect(t2.id).toBe(2);
    expect(t1.done).toBe(false);
  });
});

describe("listTodos", () => {
  it("should return all todos", () => {
    addTodo("a");
    addTodo("b");
    expect(listTodos()).toHaveLength(2);
  });

  it("should return a copy, not the internal array", () => {
    addTodo("a");
    const list = listTodos();
    list.pop();
    expect(listTodos()).toHaveLength(1);
  });
});

describe("toggleTodo", () => {
  it("should toggle done status", () => {
    const t = addTodo("test");
    const toggled = toggleTodo(t.id);
    expect(toggled.done).toBe(true);
  });

  // This test FAILS — toggleTodo returns corrupted data instead of handling missing id
  it("should return null or throw for non-existent id", () => {
    const result = toggleTodo(999);
    // Bug: result is undefined with .done flipped on undefined — should be handled
    expect(result).toBeNull();
  });
});

describe("removeTodo", () => {
  it("should remove existing todo", () => {
    const t = addTodo("test");
    expect(removeTodo(t.id)).toBe(true);
    expect(listTodos()).toHaveLength(0);
  });

  it("should return false for non-existent id", () => {
    expect(removeTodo(999)).toBe(false);
  });
});

describe("searchTodos", () => {
  it("should find exact match", () => {
    addTodo("Buy groceries");
    expect(searchTodos("Buy groceries")).toHaveLength(1);
  });

  it("should find partial match", () => {
    addTodo("Buy groceries");
    addTodo("Buy milk");
    expect(searchTodos("Buy")).toHaveLength(2);
  });

  it("should be case insensitive", () => {
    addTodo("Buy Groceries");
    expect(searchTodos("buy groceries")).toHaveLength(1);
  });

  it("should return empty array for no results", () => {
    addTodo("Buy groceries");
    expect(searchTodos("sell")).toHaveLength(0);
  });
});

describe("priority", () => {
  it("should default to medium priority", () => {
    const t = addTodo("test");
    expect(t.priority).toBe("medium");
  });

  it("should accept custom priority", () => {
    const t = addTodo("urgent task", "high");
    expect(t.priority).toBe("high");
  });

  it("should allow low priority", () => {
    const t = addTodo("someday", "low");
    expect(t.priority).toBe("low");
  });
});
