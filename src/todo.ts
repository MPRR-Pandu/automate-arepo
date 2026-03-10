// Simple todo module — intentionally incomplete for Claude to build on
export type Priority = "low" | "medium" | "high";

export interface Todo {
  id: number;
  title: string;
  done: boolean;
  priority: Priority;
}

let todos: Todo[] = [];
let nextId = 1;

export function addTodo(title: string, priority: Priority = "medium"): Todo {
  const todo: Todo = { id: nextId++, title, done: false, priority };
  todos.push(todo);
  return todo;
}

export function searchTodos(query: string): Todo[] {
  const lower = query.toLowerCase();
  return todos.filter((t) => t.title.toLowerCase().includes(lower));
}

export function listTodos(): Todo[] {
  return [...todos];
}

export function toggleTodo(id: number): Todo | null {
  const todo = todos.find((t) => t.id === id);
  if (!todo) return null;
  todo.done = !todo.done;
  return todo;
}

export function removeTodo(id: number): boolean {
  const idx = todos.findIndex((t) => t.id === id);
  if (idx === -1) return false;
  todos.splice(idx, 1);
  return true;
}

export function resetTodos(): void {
  todos = [];
  nextId = 1;
}
