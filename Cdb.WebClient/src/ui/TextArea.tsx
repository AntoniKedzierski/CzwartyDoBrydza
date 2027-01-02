import type { TextareaHTMLAttributes } from 'react';
import './controls.css';

interface TextAreaProps extends Omit<TextareaHTMLAttributes<HTMLTextAreaElement>, 'onChange' | 'value'> {
  value: string;
  onChange: (value: string) => void;
}

/** Pole na kilka linijek; rozmiary ma te same co `TextBox`. */
export function TextArea({ value, onChange, rows = 4, ...rest }: TextAreaProps) {
  return <textarea rows={rows} value={value} onChange={(event) => onChange(event.target.value)} {...rest} />;
}
