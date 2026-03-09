// Simple todo module — intentionally incomplete for Claude to build on
export interface Todo {
  id: number;
  title: string;
  done: boolean;
}

let todos: Todo[] = [];
let nextId = 1;

export function addTodo(title: string): Todo {
  const todo: Todo = { id: nextId++, title, done: false };
  todos.push(todo);
  return todo;
}

export function listTodos(): Todo[] {
  return [...todos];
}

// BUG: doesn't handle missing id
export function toggleTodo(id: number): Todo {
  const todo = todos.find((t) => t.id === id)!;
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
