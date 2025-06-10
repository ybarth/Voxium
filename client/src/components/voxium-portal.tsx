import { useEffect, useState } from "react";
import { createPortal } from "react-dom";

interface VoxiumPortalProps {
  children: React.ReactNode;
  targetId: string;
  fallback?: React.ReactNode;
}

export function VoxiumPortal({ children, targetId, fallback }: VoxiumPortalProps) {
  const [target, setTarget] = useState<HTMLElement | null>(null);

  useEffect(() => {
    // Wait for the target element to be available
    const checkForTarget = () => {
      const element = document.getElementById(targetId);
      if (element) {
        setTarget(element);
        return true;
      }
      return false;
    };

    // Check immediately
    if (checkForTarget()) return;

    // Poll for the target element if not immediately available
    const interval = setInterval(() => {
      if (checkForTarget()) {
        clearInterval(interval);
      }
    }, 100);

    // Clean up after 5 seconds
    const timeout = setTimeout(() => {
      clearInterval(interval);
    }, 5000);

    return () => {
      clearInterval(interval);
      clearTimeout(timeout);
    };
  }, [targetId]);

  if (!target) {
    return fallback ? <>{fallback}</> : null;
  }

  return createPortal(children, target);
}

// Higher-order component for easier portal usage
export function withVoxiumPortal<T extends object>(
  Component: React.ComponentType<T>,
  targetId: string,
  fallback?: React.ReactNode
) {
  return function PortalWrapper(props: T) {
    return (
      <VoxiumPortal targetId={targetId} fallback={fallback}>
        <Component {...props} />
      </VoxiumPortal>
    );
  };
}