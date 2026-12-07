# frozen_string_literal: true

require "rails_helper"

module Worker

  RSpec.describe Process do
    subject(:process) { described_class.new(thread_count: 1) }

    before do
      # Each process registers its metrics so each example needs its own registry
      allow(Prometheus::Client).to receive(:registry).and_return(Prometheus::Client::Registry.new)

      # Errors are normally logged and swallowed, raise them so they fail the example instead
      allow(process).to receive(:capture_errors).and_yield
    end

    describe "#work" do
      it "runs each job and returns false when there was no work to do" do
        expect(process.send(:work, 0)).to be false
      end
    end

    describe "#run_task" do
      it "runs a task which is due and schedules its next run" do
        scheduled_task = ScheduledTask.create!(name: "PruneWebhookRequestsScheduledTask", next_run_after: 1.minute.ago)
        task = instance_double(PruneWebhookRequestsScheduledTask, call: nil)
        allow(PruneWebhookRequestsScheduledTask).to receive(:new).and_return(task)

        process.send(:run_task, PruneWebhookRequestsScheduledTask)

        expect(task).to have_received(:call)
        expect(scheduled_task.reload.next_run_after).to be > Time.current
      end
    end

    describe "tasks thread" do
      subject(:process) { described_class.new(thread_count: 1, task_sleep_time: 0.01) }

      before do
        # This example is about errors being logged and swallowed, so use the real capture_errors
        allow(process).to receive(:capture_errors).and_call_original
      end

      it "keeps running when acquiring the tasks role raises an error" do
        calls = 0
        allow(WorkerRole).to receive(:acquire) do
          calls += 1
          raise ActiveRecord::Deadlocked, "Deadlock found when trying to get lock" if calls == 1

          false
        end
        allow(WorkerRole).to receive(:release).and_return(false)

        process.send(:start_tasks_thread)
        thread = process.instance_variable_get(:@threads).last
        deadline = Time.now + 10
        sleep 0.01 while calls < 3 && thread.alive? && Time.now < deadline

        expect(calls).to be >= 3
        expect(thread).to be_alive
      ensure
        process.instance_variable_get(:@exit_pipe_write).close
        thread&.join(5)
      end
    end
  end

end
