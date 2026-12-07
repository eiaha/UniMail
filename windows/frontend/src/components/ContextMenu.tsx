import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { ChevronRight } from 'lucide-react';

export interface ContextMenuItem {
  id: string;
  label?: string;
  icon?: React.ReactNode;
  shortcut?: string;
  danger?: boolean;
  disabled?: boolean;
  divider?: boolean;
  onClick?: () => void;
  children?: ContextMenuItem[];
}

interface ContextMenuProps {
  x: number;
  y: number;
  items: ContextMenuItem[];
  onClose: () => void;
}

export const ContextMenu: React.FC<ContextMenuProps> = ({ x, y, items, onClose }) => {
  const menuRef = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState({ left: x, top: y });
  const [openSubId, setOpenSubId] = useState<string | null>(null);

  useLayoutEffect(() => {
    const el = menuRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    let left = x;
    let top = y;
    if (left + rect.width > vw - 10) left = Math.max(8, vw - rect.width - 10);
    if (top + rect.height > vh - 10) top = Math.max(8, vh - rect.height - 10);
    setPos({ left, top });
  }, [x, y, items.length]);

  useEffect(() => {
    const onDown = (e: MouseEvent) => {
      if (menuRef.current && !menuRef.current.contains(e.target as Node)) {
        onClose();
      }
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        onClose();
      }
    };
    const onScroll = () => onClose();
    window.addEventListener('mousedown', onDown);
    window.addEventListener('keydown', onKey, true);
    window.addEventListener('resize', onClose);
    window.addEventListener('blur', onClose);
    window.addEventListener('wheel', onScroll, { passive: true });
    return () => {
      window.removeEventListener('mousedown', onDown);
      window.removeEventListener('keydown', onKey, true);
      window.removeEventListener('resize', onClose);
      window.removeEventListener('blur', onClose);
      window.removeEventListener('wheel', onScroll);
    };
  }, [onClose]);

  const flipSubLeft = pos.left + 400 > window.innerWidth;

  return (
    <div
      ref={menuRef}
      className="ctx-menu"
      style={{ left: pos.left, top: pos.top }}
      onContextMenu={(e) => e.preventDefault()}
    >
      {items.map((item) => {
        if (item.divider) {
          return <div key={item.id} className="ctx-menu-divider" />;
        }
        const hasChildren = Boolean(item.children && item.children.length > 0);
        return (
          <div
            key={item.id}
            className="ctx-menu-item-wrap"
            onMouseEnter={() => setOpenSubId(hasChildren ? item.id : null)}
          >
            <button
              type="button"
              disabled={item.disabled}
              className={`ctx-menu-item ${item.danger ? 'danger' : ''}`}
              onClick={() => {
                if (item.disabled || hasChildren) return;
                item.onClick?.();
                onClose();
              }}
            >
              <span className="ctx-menu-left">
                <span className="ctx-menu-icon">{item.icon}</span>
                <span>{item.label}</span>
              </span>
              {hasChildren ? (
                <ChevronRight size={13} style={{ opacity: 0.6 }} />
              ) : item.shortcut ? (
                <span className="ctx-menu-shortcut">{item.shortcut}</span>
              ) : null}
            </button>

            {hasChildren && openSubId === item.id && (
              <div
                className="ctx-menu ctx-submenu"
                style={flipSubLeft ? { right: 'calc(100% - 4px)', left: 'auto' } : { left: 'calc(100% - 4px)' }}
              >
                {item.children!.map((sub) =>
                  sub.divider ? (
                    <div key={sub.id} className="ctx-menu-divider" />
                  ) : (
                    <button
                      key={sub.id}
                      type="button"
                      disabled={sub.disabled}
                      className={`ctx-menu-item ${sub.danger ? 'danger' : ''}`}
                      onClick={() => {
                        if (sub.disabled) return;
                        sub.onClick?.();
                        onClose();
                      }}
                    >
                      <span className="ctx-menu-left">
                        <span className="ctx-menu-icon">{sub.icon}</span>
                        <span>{sub.label}</span>
                      </span>
                    </button>
                  ),
                )}
              </div>
            )}
          </div>
        );
      })}
    </div>
  );
};
