## UI/UX Review Checklist

### Accessibility (WCAG 2.1 AA)
- [ ] All images have descriptive alt text
- [ ] Interactive elements are keyboard-navigable (Tab, Enter, Escape)
- [ ] Form inputs have associated `<label>` elements
- [ ] Color contrast meets 4.5:1 for text, 3:1 for large text
- [ ] Focus indicators are visible and not suppressed
- [ ] ARIA attributes used only when semantic HTML is insufficient
- [ ] Error messages announced to screen readers (aria-live or role="alert")
- [ ] Skip navigation link present for content-heavy pages

### Responsive Design
- [ ] Layout works at 320px (small mobile)
- [ ] Layout works at 768px (tablet)
- [ ] Layout works at 1024px (small desktop)
- [ ] Layout works at 1440px (large desktop)
- [ ] Touch targets >= 44x44px on mobile
- [ ] No horizontal scrolling at any breakpoint
- [ ] Font sizes use rem/em, not px
- [ ] Images are responsive (max-width: 100%)

### Component Structure
- [ ] Components are small and single-purpose
- [ ] Props are typed (TypeScript interfaces)
- [ ] No prop drilling beyond 2 levels (use context/state management)
- [ ] State is minimal — derived values are computed, not stored
- [ ] Side effects isolated in useEffect/actions, not in render

### UX Patterns
- [ ] Loading states shown for async operations (>300ms)
- [ ] Error states include recovery actions ("Retry", "Go back")
- [ ] Empty states provide guidance ("No items yet. Create one.")
- [ ] Optimistic updates used where safe (toggle, like, bookmark)
- [ ] Skeleton screens for layout-stable content, spinners for indeterminate
- [ ] Destructive actions require confirmation
- [ ] Success feedback shown after mutations

### Security (Frontend)
- [ ] No innerHTML with user-provided content (use textContent or sanitize)
- [ ] No inline event handlers in HTML (onclick="...")
- [ ] No eval() or Function() with dynamic input
- [ ] URLs from config/env, not hardcoded
- [ ] User content sanitized before render
