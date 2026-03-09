import { describe, it, expect, beforeEach } from "vitest";
import { addTodo, listTodos, toggleTodo, removeTodo, resetTodos } from "../src/todo.js";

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

  // This test FAILS — exposes the bug
  it("should throw for non-existent id", () => {
    expect(() => toggleTodo(999)).toThrow();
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
